#!/usr/bin/python3
#
# the script start/stop the http siege tool in parallel on each VM with the name prefix set by environemnt variabe VM_PREFIX (default to "vm-test")
# customize siege options with the SIEGE_OPTIONS environment vraible:
#   export SIEGE_OPTIONS="--concurrent 10 --benchmark --json-output --time 2m"
#
# prerequisite:
# the siege tool (https://github.com/JoeDog/siege/) must already be installed on the VMs.

import json
import os
import queue
import subprocess
import sys

from threading import Thread

DEFAULT_VM_PREFIX = "vm-test"
DEFAULT_SIEGE_OPTIONS="--concurrent 10 --benchmark --json-output --time 3h"
SSH_OPTIONS="-o LogLevel=ERROR -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10"
SIEGE_URL_FILE="/tmp/siege-file"
SIEGE_RESULT_FILE="/tmp/siege-results"
NUM_THREADS = 60

input_q = queue.Queue()
output_q = queue.Queue()

def usage():
    print("start   start iperf traffic")
    print("stop    stop iperf traffic")
    print("status  check iperf test status")

def thread_siege(i, q):
    while True:
        item = q.get()
        if item["ip"] == "None" or item["ip"].count(".") != 3:     # no ipv4 address
            output_q.put(f'{item["tag"]} ........ no ipv4 address')
        else:
            ping_command = (f'ping -c 2 -W 1 -q -i 0.5 {item["ip"]}')
            status, _ = subprocess.getstatusoutput(f'{ping_command}')
            if status == 0:
                for element in item["commands"]:
                    if element["ssh"]:
                        ssh_command = f'ssh -i ~/.ssh/id_ed25519_vm {SSH_OPTIONS} cnv_orch_dev@{item["ip"]} "{element["command"]}" 2>&1'
                        status, result = subprocess.getstatusoutput(ssh_command)
                    else:
                        status, result = subprocess.getstatusoutput(element["command"])
                if result:
                    result = f"\n{result}"
                if status == 0:
                    output_q.put(f'{item["tag"]} ========{result}')
                else:
                    output_q.put(f'{item["tag"]} ........{result}')
            else:
                output_q.put(f'{item["tag"]} ........ ip not reachable')
        q.task_done()

if __name__ == "__main__":
    if len(sys.argv) == 1 or sys.argv[1] not in ["start", "stop", "status"]:
        usage()
    else:
        vm_prefix = os.getenv('VM_PREFIX', DEFAULT_VM_PREFIX)
        siege_options = os.getenv('SIEGE_OPTIONS', DEFAULT_SIEGE_OPTIONS)

        if sys.argv[1] == "start":
            print(f"starting http siege [{siege_options}] ...")

        # get list of vm maatching prefix and their ip
        map_str = 'map({name: .metadata.name, namespace: .metadata.namespace, ip: .status.interfaces[0].ipAddress})'
        select_str = f'map(select(.name|startswith(\\"{vm_prefix}\\")))'
        status, result = subprocess.getstatusoutput(f'oc get vmi -A -o json | jq -rc ".items | {map_str} | {select_str}"')
        vm_list = json.loads(result)

        with open(SIEGE_URL_FILE, mode="w") as fh:
            for item in vm_list:
                fh.write(f'http://{item["ip"]}:8888')

        # start worker threads
        for i in range(NUM_THREADS):
            worker = Thread(target=thread_siege, args=(i, input_q))
            worker.setDaemon(True)
            worker.start()

        # fill the input queue
        for item in vm_list:
            vm_fqdn = f'{item["namespace"]}/{item["name"]}'
            vm_ip = item["ip"] if item["ip"] else "None"
            tag =  f"{vm_fqdn:64} {vm_ip:15}"
            if sys.argv[1] == "start":
                commands = [{"ssh": False, "command": f"scp {SSH_OPTIONS} {SIEGE_URL_FILE} {vm_ip}:{SIEGE_URL_FILE} > /dev/null 2>&1"},
                            {"ssh": True, "command": f"sudo nohup siege {siege_options} --file {SIEGE_URL_FILE} > {SIEGE_RESULT_FILE} 2>&1 &"}]
            elif sys.argv[1] == "stop":
                commands = [{"ssh": True, "command": "sudo pkill siege"}]
            else:   # must be status option
                commands = [{"ssh": True, "command": f"sudo pgrep --list-full siege; cat {SIEGE_RESULT_FILE}"}]
            input_q.put({"tag": tag, "ip": vm_ip, "commands": commands })

        # display result
        count = 0
        while count != len(vm_list):          # should have as many items in output queue as input queue
            msg = output_q.get(block=True)    # get item from output queue, wait until item available
            print(msg)
            count += 1

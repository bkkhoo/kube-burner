#!/usr/bin/python3
#
# the script start/stop the stress tool in parallel on each VM with the name prefix set by environemnt variabe VM_PREFIX (default to "vm-test")
# customize iperf options with the SIEGE_OPTIONS environment vraible:
#   export IPERF_OPTIONS="--enhanced --bandwidth=500m --output=iperf.log --interval=60 --time=10800"
#
# prerequisite:
# the iperf tool (https://iperf.fr/) must already be installed on the VMs.

import json
import os
import queue
import subprocess
import sys

from threading import Thread

DEFAULT_VM_PREFIX = "vm-test"
DEFAULT_IPERF_OPTIONS="--enhanced --bandwidth=100m --output=iperf.log --interval=60 --time=10800"
SSH_OPTIONS="-o LogLevel=ERROR -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10"
IPERF_SERVER_PROCESS="/bin/iperf -s -u"
NUM_THREADS = 60

input_q = queue.Queue()
output_q = queue.Queue()

def usage():
    print("start   start iperf traffic")
    print("stop    stop iperf traffic")
    print("status  check iperf test status")

def thread_iperf(i, q):
    while True:
        item = q.get()
        if item["ip"] == "None" or item["ip"].count(".") != 3:     # no ipv4 address
            output_q.put(f'{item["tag"]} ........ no ipv4 address')
        else:
            command = (f'ping -c 2 -W 1 -q -i 0.5 {item["ip"]}')
            status, _ = subprocess.getstatusoutput(f'{command}')
            if status == 0:
                ssh_command = f'ssh -i ~/.ssh/id_ed25519_vm {SSH_OPTIONS} cnv_orch_dev@{item["ip"]} "{item["command"]}" 2>&1'
                status, result = subprocess.getstatusoutput(ssh_command)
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
        iperf_options = os.getenv('IPERF_OPTIONS', DEFAULT_IPERF_OPTIONS)

        if sys.argv[1] == "start":
            print(f"starting iperf traffic [{iperf_options}] ...")

        # get list of vm maatching prefix and their ip
        map_str = 'map({name: .metadata.name, namespace: .metadata.namespace, ip: .status.interfaces[0].ipAddress})'
        select_str = f'map(select(.name|startswith(\\"{vm_prefix}\\")))'
        status, result = subprocess.getstatusoutput(f'oc get vmi -A -o json | jq -rc ".items | {map_str} | {select_str}"')
        vm_list = json.loads(result)

        # start worker threads
        for i in range(NUM_THREADS):
            worker = Thread(target=thread_iperf, args=(i, input_q))
            worker.setDaemon(True)
            worker.start()

        # drop the last ip if number of ip are odd
        vm_count = len(vm_list)
        if sys.argv[1] == "start" and (vm_count % 2) != 0:
            vm_list.pop()
            vm_count -= 1

        # fill the input queue
        index = 0
        for item in vm_list:
            vm_fqdn = f'{item["namespace"]}/{item["name"]}'
            vm_ip = item["ip"] if item["ip"] else "None"
            if sys.argv[1] == "start":
                target_index =  vm_count - index - 1
                target_fqdn = f'{vm_list[target_index]["namespace"]}/{vm_list[target_index]["name"]}'
                target_ip = f'{vm_list[target_index]["ip"]}'
                tag = f"{vm_fqdn}({vm_ip}) --> {target_fqdn}({target_ip})"
                command = f"sudo nohup iperf {iperf_options} --client={target_ip} > /dev/null 2>&1 &"
                index += 1
            elif sys.argv[1] == "stop":
                tag =  f"{vm_fqdn:64} {vm_ip:15}"
                command = f"sudo pgrep -a iperf | grep -v grep | grep -v \"{IPERF_SERVER_PROCESS}\" | cut -d' ' -f1 | xargs sudo kill -9"
            else:   # must be status option
                tag =  f"{vm_fqdn:64} {vm_ip:15}"
                command = f"sudo pgrep -a iperf | grep -v grep | grep -v \"{IPERF_SERVER_PROCESS}\""
            input_q.put({"tag": tag, "ip": vm_ip, "command": command })

        # display result
        count = 0
        while count != len(vm_list):          # should have as many items in output queue as input queue
            msg = output_q.get(block=True)    # get item from output queue, wait until item available
            print(msg)
            count += 1

#!/usr/bin/python3
#
# the script start/stop random cpu and memory load in parallel on each VM with the name prefix set by environemnt variabe VM_PREFIX (default to "vm-test")
#

import json
import os
import queue
import subprocess
import sys

from threading import Thread

DEFAULT_VM_PREFIX = "vm-test"
SSH_OPTIONS="-o LogLevel=ERROR -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10"
NUM_THREADS = 60

input_q = queue.Queue()
output_q = queue.Queue()

def usage():
    print("start   start random cpu and memory load")
    print("stop    stop random cpu and memory load")
    print("status  check random cpu and memory load status")

def random_load(i, q):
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

        if sys.argv[1] == "start":
            print(f"starting random cpu and memory load ...")

        # get list of vm maatching prefix and their ip
        map_str = 'map({name: .metadata.name, namespace: .metadata.namespace, ip: .status.interfaces[0].ipAddress})'
        select_str = f'map(select(.name|startswith(\\"{vm_prefix}\\")))'
        status, result = subprocess.getstatusoutput(f'oc get vmi -A -o json | jq -rc ".items | {map_str} | {select_str}"')
        vm_list = json.loads(result)

        # start worker threads
        for i in range(NUM_THREADS):
            worker = Thread(target=random_load, args=(i, input_q))
            worker.setDaemon(True)
            worker.start()

        # fill the input queue
        for item in vm_list:
            vm_fqdn = f'{item["namespace"]}/{item["name"]}'
            vm_ip = item["ip"] if item["ip"] else "None"
            if sys.argv[1] == "start":
                command = f"sudo nohup /opt/generate-random-load.py > /dev/null 2>&1 &"
            elif sys.argv[1] == "stop":
                command = "sudo pkill -9 generate\-random"
            else:   # must be status option
                command = 'sudo top -n 1 -b -p \$(pgrep -d"," "generate\-random")'
            input_q.put({"tag": f"{vm_fqdn:64} {vm_ip:15}", "ip": vm_ip, "command": command })

        # display result
        count = 0
        while count != len(vm_list):          # should have as many items in output queue as input queue
            msg = output_q.get(block=True)    # get item from output queue, wait until item available
            print(msg)
            count += 1

#!/usr/bin/python3
#
# the python script get the ip address of af each VM with the name prefix set by environemnt variabe VM_PREFIX (default to "vm-test"), and try to ping the ip address in parallel
#
# use with xargs to migrate all unreachable vm:
#   ./ping-vm.py | grep -v "is up" | awk '{print $1}' | if [ ${PIPESTATUS[0]} != 0 ]; then xargs ./action-on-vm.sh migrate; fi

import json
import os
import queue
import subprocess
import sys

from threading import Thread

DEFAULT_VM_PREFIX = "vm-test"
NUM_THREADS = 60

input_q = queue.Queue()
output_q = queue.Queue()

def thread_ping(i, q):
    while True:
        item = q.get()
        if item["ip"] == "None" or item["ip"].count(".") != 3:     # no ipv4 address
            output_q.put(f'{item["tag"]} no ipv4 address')
        else:
            status, result = subprocess.getstatusoutput(f'{item["command"]}')
            if status == 0:
                output_q.put(f'{item["tag"]} is up    {result}')
            else:
                output_q.put(f'{item["tag"]} is down  {result}')
        q.task_done()

if __name__ == "__main__":
    # get list of vm maatching prefix and their ip
    vm_prefix = os.getenv('VM_PREFIX', DEFAULT_VM_PREFIX)
    map_str = 'map({name: .metadata.name, namespace: .metadata.namespace, ip: .status.interfaces[0].ipAddress})'
    select_str = f'map(select(.name|startswith(\\"{vm_prefix}\\")))'
    status, result = subprocess.getstatusoutput(f'oc get vmi -A -o json | jq -rc ".items | {map_str} | {select_str}"')
    vm_list = json.loads(result)

    # start worker threads
    for i in range(NUM_THREADS):
        worker = Thread(target=thread_ping, args=(i, input_q))
        worker.setDaemon(True)
        worker.start()

    # fill the input queue
    for item in vm_list:
        vm_fqdn = f'{item["namespace"]}/{item["name"]}'
        vm_ip = item["ip"] if item["ip"] else "None"
        command = (f'ping -c 5 -W 1 -q -i 0.5 {vm_ip} | grep rtt')
        input_q.put({"tag": f"{vm_fqdn:64} {vm_ip:15}", "ip": vm_ip, "command": command })

    # display result
    exit_code = 0
    count = 0
    while count != len(vm_list):          # should have as many items in output queue as input queue
        msg = output_q.get(block=True)    # get item from output queue, wait until item available
        if "is up" not in msg:
            exit_code = 1
        print(msg)
        count += 1
    sys.exit(exit_code)

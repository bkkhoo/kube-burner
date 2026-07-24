#!/bin/bash
#
# the script start/stop the stress tool on each VM with the name prefix set by environemnt variabe VM_PREFIX (default to "vm-test")
# customize stress options with the SIEGE_OPTIONS environment vraible:
#   export STRESS_OPTIONS="--cpu 4"
#
# prerequisite:
# the stress toool (https://www.geeksforgeeks.org/linux-stress-command-with-examples/) must already be installed on the VMs.

DEFAULT_VM_PREFIX="vm-test"
DEFAULT_STRESS_OPTIONS="--cpu 2 --vm 1 --vm-bytes 10G --vm-stride 4096 --vm-keep --hdd 1 --hdd-bytes 1G --io 1 --timeout 10800"
SSH_OPTIONS="-o LogLevel=ERROR -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10"

vm_prefix="${VM_PREFIX:=$DEFAULT_VM_PREFIX}"
stress_options="${STRESS_OPTIONS:=$DEFAULT_STRESS_OPTIONS}"

case "$1" in
    start )
        shift
        command="cd /opt; sudo nohup stress ${stress_options} > /dev/null 2>&1 &"
        echo "starting stress test [${stress_options}] ..."
        ;;
    stop )
        shift
        command="sudo pkill -9 stress"
        echo "stopping stress test ..."
        ;;
    status )
        shift
        command='sudo top -n 1 -b -p $(pgrep -d"," stress)'
        ;;
    * )
        shift
        command=""
        echo "start   start stress test"
        echo "stop    stop stress test"
        echo "status  check if stress test is running"
        exit 1
        ;;
esac

if [ "${command}" != "" ]; then   # just in case
    for x in $(oc get vmi -A -o json | jq -rc ".items[] | select(.metadata.name|startswith(\"${vm_prefix}\")) | {\"name\": .metadata.name, \"namespace\": .metadata.namespace, \"ip\": .status.interfaces[0].ipAddress}"); do
        ns=$(echo ${x} | jq -r .namespace)
        vm=$(echo ${x} | jq -r .name)
        vm_fqdn="${ns}/${vm}"
        ip=$(echo ${x} | jq -r .ip)
        echo -n "${vm_fqdn} ${ip} "
        output="$(ssh -i ~/.ssh/id_ed25519_vm ${SSH_OPTIONS} cnv_orch_dev@${ip} ${command} 2>&1)"
        state=$([ $? == 0 ] && echo -n "=============" || echo -n ".............")
        printf "%s\n%s\n" "${state}" "${output}"
    done
fi

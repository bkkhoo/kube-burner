#!/bin/bash
# the script get the ip address of af each VM with the name prefix set by environemnt variabe VM_PREFIX (default to "vm-test"), and try to ping the ip address
#
# use with xargs to migrate all unreachable vm:
#   ./ping-vm.sh | grep "ping failure" | awk '{print $1}' | if [ ${PIPESTATUS[0]} != 0 ]; then xargs ./action-on-vm.sh migrate; fi

DEFAULT_VM_PREFIX="vm-test"

vm_prefix="${VM_PREFIX:=$DEFAULT_VM_PREFIX}"
exit_code=0

for x in $(oc get vmi -A -o json | jq -rc ".items[] | select(.metadata.name|startswith(\"${vm_prefix}\")) | {\"name\": .metadata.name, \"namespace\": .metadata.namespace, \"ip\": .status.interfaces[0].ipAddress}"); do
    ns=$(echo ${x} | jq -r .namespace)
    vm=$(echo ${x} | jq -r .name)
    vm_fqdn="${ns}/${vm}"
    ip=$(echo ${x} | jq -r .ip)
    if [ "${ip}" != "null" ]; then
        result="$(ping -c 2 -W 1 -q -i 0.5 ${ip} | grep 'rtt')"
        if [ ${PIPESTATUS[0]} == 0 ]; then
            printf  "%-64s %-15s ok %s\n" "${vm_fqdn}" "${ip}" "${result}"
        else
            printf  "%-64s %-15s ping failure %s\n" "${vm_fqdn}" "${ip}" "${result}"
            exit_code=1
        fi
    else
        printf  "%-64s %-15s no ip\n" "${vm_fqdn}" ""
        exit_code=1
    fi
done
exit ${exit_code}

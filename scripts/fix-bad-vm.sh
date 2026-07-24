#!/bin/bash
# the script get the list of VMs with the name prefix set by environemnt variabe VM_PREFIX (default to "vm-test"), it attempts to fix bad VMs:
# - VM not running  ->             start the VM
# - VM has no ip address ->        restart the VM
# - VM has ip but not reachable -> migrate vm

DEFAULT_VM_PREFIX="vm-test"

vm_prefix="${VM_PREFIX:=$DEFAULT_VM_PREFIX}"
ocp_endpoint="$(oc whoami --show-server)"
ocp_token="$(oc whoami --show-token)"

for x in $(oc get vm -A -o json | jq -rc ".items[] | select(.metadata.name|startswith(\"${vm_prefix}\")) | {\"name\": .metadata.name, \"namespace\": .metadata.namespace, \"ready\": .status.ready}"); do
    ns=$(echo ${x} | jq -r .namespace)
    vm=$(echo ${x} | jq -r .name)
    vm_fqdn="${ns}/${vm}"
    ready=$(echo ${x} | jq -r .ready)
    action="na"
    if [ "${ready}" == "true" ]; then
        ip="$(oc -n ${ns} get vmi ${vm} -o json | jq -r .status.interfaces[0].ipAddress)"
        if [ "${ip}" != "null" ]; then
            ping -c 2 -W 1 -q -i 0.5 ${ip} > /dev/null
            if [ ${PIPESTATUS[0]} != 0 ]; then
                action="migrate"
            fi
        else
            action="restart"
        fi
    else
        action="start"
    fi
    if [ "${action}" != "na" ]; then
        printf "%-64s action: %s\n" "${vm_fqdn}" "${action}"
        curl -k -X PUT -H "Authorization: Bearer ${ocp_token}" "${ocp_endpoint}/apis/subresources.kubevirt.io/v1/namespaces/${ns}/virtualmachines/${vm}/${action}"
    else
        printf "%-64s action: %s\n" "${vm_fqdn}" "${action}"
    fi
done

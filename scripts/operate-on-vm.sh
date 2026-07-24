#!/bin/bash
# the script accepts 2 or more arguments
#   <start|stop|restart|migrate> <namespace/vm-name> <namespace/vm-name> ...
#

ocp_endpoint="$(oc whoami --show-server)"
ocp_token="$(oc whoami --show-token)"

action="${1}"
shift

for x in "${@}"; do
    IFS='/' read -ra splitted <<< "${x}"
    ns="${splitted[0]}"
    vm="${splitted[1]}"
    echo "${action} ${ns}/${vm}"
    curl -k -X PUT -H "Authorization: Bearer ${ocp_token}" "${ocp_endpoint}/apis/subresources.kubevirt.io/v1/namespaces/${ns}/virtualmachines/${vm}/${action}"
done

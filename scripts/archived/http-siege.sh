#!/bin/bash
#
# the script start/stop the http siege tool on each VM with the name prefix set by environemnt variabe VM_PREFIX (default to "vm-test")
# customize siege options with the SIEGE_OPTIONS environment vraible:
#   export SIEGE_OPTIONS="--concurrent 10 --benchmark --json-output --time 2m"
#
# prerequisite:
# the siege toool (https://github.com/JoeDog/siege/) must already be installed on the VMs.

DEFAULT_VM_PREFIX="vm-test"
DEFAULT_SIEGE_OPTIONS="--concurrent 10 --benchmark --json-output --time 3h"
SSH_OPTIONS="-o LogLevel=ERROR -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10"
SIEGE_URL_FILE="/tmp/siege-file"
SIEGE_RESULT_FILE="/tmp/siege-results"

vm_prefix="${VM_PREFIX:=$DEFAULT_VM_PREFIX}"
siege_options="${SIEGE_OPTIONS:=$DEFAULT_SIEGE_OPTIONS}"

gather_vm_ip() {
    local ip_addrs=()
    for x in $(oc get vmi -A -o json | jq -rc ".items[] | select(.metadata.name|startswith(\"${vm_prefix}\")) | {\"name\": .metadata.name, \"namespace\": .metadata.namespace, \"ip\": .status.interfaces[0].ipAddress}"); do
        ip="$(echo ${x} | jq -r .ip)"
        if [ "${ip}" != "null" ]; then
            ip_addrs+=(${x})
        fi
    done
    echo "${ip_addrs[@]}"
}

start_siege() {
    echo "gathering ip addresses of VMs ..."
    vms=($(gather_vm_ip))    # make the returned string into array
    vm_count="${#vms[@]}"
    if [ $(( ${vm_count} % 2 )) -eq 1 ]; then   # drop the last ip if number of ip are odd
        (( vm_count-=1 ))
        unset vms[-1]
    fi
    echo "preparing siege targets ..."
    rm -f ${SIEGE_URL_FILE}
    for vm in ${vms[@]}; do
        target_ip="$(echo ${vm} | jq -r .ip)"
        echo "http://${target_ip}:8888" >> ${SIEGE_URL_FILE}
    done
    echo "strating http siege [${siege_options}]..."
    index=0
    for vm in ${vms[@]}; do
        client_fqdn="$(echo ${vm} | jq -r .namespace)/$(echo ${vm} | jq -r .name)"
        client_ip="$(echo ${vms[${index}]} | jq -r .ip)"
        echo -n "  http siege  ${client_fqdn} ${client_ip} "
        scp ${SIEGE_URL_FILE} ${client_ip}:${SIEGE_URL_FILE} > /dev/null 2>&1
        command="sudo nohup siege ${siege_options} --file ${SIEGE_URL_FILE} > ${SIEGE_RESULT_FILE} 2>&1 &"
        output="$(ssh -i ~/.ssh/id_ed25519_vm ${SSH_OPTIONS} cnv_orch_dev@${client_ip} -- /bin/bash -c \"${command}\" 2>&1)"
        state=$([ $? == 0 ] && echo "=============" || echo ".............")
        echo "${state}"
        (( index+=1 ))
    done
}

stop_siege() {
    echo "gathering ip addresses of VMs ..."
    vms="$(gather_vm_ip)"
    echo "stopping http siege ..."
    for vm in ${vms}; do
        client_fqdn="$(echo ${vm} | jq -r .namespace)/$(echo ${vm} | jq -r .name)"
        client_ip="$(echo ${vm} | jq -r .ip)"
        command="sudo pkill siege"
        output="$(ssh -i ~/.ssh/id_ed25519_vm ${SSH_OPTIONS} cnv_orch_dev@${client_ip} -- ${command} 2>&1)"
        state=$([ $? == 0 ] && echo "=============" || echo ".............")
        echo "${client_fqdn} ${client_ip} ${state}"
        (( index+=1 ))
    done
}

siege_status() {
    echo "gathering ip addresses of VMs ..."
    vms="$(gather_vm_ip)"
    for vm in ${vms[@]}; do
        client_fqdn="$(echo ${vm} | jq -r .namespace)/$(echo ${vm} | jq -r .name)"
        client_ip="$(echo ${vm} | jq -r .ip)"
        command="sudo pgrep --list-full siege; cat ${SIEGE_RESULT_FILE}"
        output="$(ssh -i ~/.ssh/id_ed25519_vm ${SSH_OPTIONS} cnv_orch_dev@${client_ip} -- /bin/sh -c \"${command}\" 2>&1)"
        state=$([ $? == 0 ] && echo -e "=============\n${output}\n" || echo ".............")
        echo "${client_fqdn} ${client_ip} (${siege_options}) ${state}"
        (( index+=1 ))
    done
}

case "$1" in
    start )
        shift
        start_siege
        ;;
    stop )
        shift
        stop_siege
        ;;
    status )
        shift
        siege_status
        ;;
    * )
        shift
        command=""
        echo "start   start http siege"
        echo "stop    stop http siege"
        echo "status  check http siege test status"
        exit 1
        ;;
esac

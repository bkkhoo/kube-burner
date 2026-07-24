#!/bin/bash
#
# the script start/stop the stress tool on each VM with the name prefix set by environemnt variabe VM_PREFIX (default to "vm-test")
# customize iperf options with the SIEGE_OPTIONS environment vraible:
#   export IPERF_OPTIONS="--enhanced --bandwidth=500m --output=iperf.log --interval=60 --time=10800"
#
# prerequisite:
# the iperf toool (https://iperf.fr/) must already be installed on the VMs.

DEFAULT_VM_PREFIX="vm-test"
SSH_OPTIONS="-o LogLevel=ERROR -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10"
DEFAULT_IPERT_OPTIONS="--enhanced --bandwidth=100m --output=iperf.log --interval=60 --time=10800"
IPERF_SERVER_PROCESS="/bin/iperf --server"

vm_prefix="${VM_PREFIX:=$DEFAULT_VM_PREFIX}"
iperf_options="${IPERF_OPTIONS:=$DEFAULT_IPERT_OPTIONS}"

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

start_traffic() {
    echo "gathering ip addresses of VMs ..."
    vms=($(gather_vm_ip))    # make the returned string into array
    vm_count="${#vms[@]}"
    if [ $(( ${vm_count} % 2 )) -eq 1 ]; then   # drop the last ip if number of ip are odd
        (( vm_count-=1 ))
        unset vms[-1]
    fi
    echo "strating iperf traffic [${iperf_options}] ..."
    index=0
    for vm in ${vms[@]}; do
        client_fqdn="$(echo ${vm} | jq -r .namespace)/$(echo ${vm} | jq -r .name)"
        client_ip="$(echo ${vms[${index}]} | jq -r .ip)"
        reverse=$(( vm_count - index - 1 ))
        server_json="$(echo ${vms[${reverse}]})"
        server_fqdn="$(echo ${server_json} | jq -r .namespace)/$(echo ${server_json} | jq -r .name)"
        server_ip="$(echo ${server_json} | jq -r .ip)"
        echo -n "  iperf traffic  ${client_fqdn} ${client_ip} ---> ${server_fqdn} ${server_ip} "
        command="sudo nohup iperf ${iperf_options} --client=${server_ip} > /dev/null 2>&1 &"
        output="$(ssh -i ~/.ssh/id_ed25519_vm ${SSH_OPTIONS} cnv_orch_dev@${client_ip} -- ${command} 2>&1)"
        state=$([ $? == 0 ] && echo "=============" || echo ".............")
        echo "${state}"
        (( index+=1 ))
    done
}

stop_traffic() {
    echo "gathering ip addresses of VMs ..."
    vms="$(gather_vm_ip)"
    echo "stopping iperf traffic ..."
    for vm in ${vms}; do
        client_fqdn="$(echo ${vm} | jq -r .namespace)/$(echo ${vm} | jq -r .name)"
        client_ip="$(echo ${vm} | jq -r .ip)"
        command="sudo pgrep -a iperf | grep -v grep | grep -v \"${IPERF_SERVER_PROCESS}\" | cut -d' ' -f1 | xargs sudo kill -9"
        output="$(ssh -i ~/.ssh/id_ed25519_vm ${SSH_OPTIONS} cnv_orch_dev@${client_ip} -- ${command} 2>&1)"
        state=$([ $? == 0 ] && echo "=============" || echo ".............")
        echo "${client_fqdn} ${client_ip} ${state}"
        (( index+=1 ))
    done
}

iperf_status() {
    echo "gathering ip addresses of VMs ..."
    vms="$(gather_vm_ip)"
    for vm in ${vms[@]}; do
        client_fqdn="$(echo ${vm} | jq -r .namespace)/$(echo ${vm} | jq -r .name)"
        client_ip="$(echo ${vm} | jq -r .ip)"
        command="sudo pgrep -a iperf | grep -v grep | grep -v \"${IPERF_SERVER_PROCESS}\""
        output="$(ssh -i ~/.ssh/id_ed25519_vm ${SSH_OPTIONS} cnv_orch_dev@${client_ip} -- ${command} 2>&1)"
        state=$([ $? == 0 ] && echo -e "=============\n${output}\n" || echo ".............")
        echo "${client_fqdn} ${client_ip} ${state}"
        (( index+=1 ))
    done
}

case "$1" in
    start )
        shift
        start_traffic
        ;;
    stop )
        shift
        stop_traffic
        ;;
    status )
        shift
        iperf_status
        ;;
    * )
        shift
        command=""
        echo "start   start iperf traffic"
        echo "stop    stop iperf traffic"
        echo "status  check iperf test status"
        exit 1
        ;;
esac

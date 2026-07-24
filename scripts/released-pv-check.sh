#!/bin/bash
# the script checks if the Released PV are still bound to to PVC; optionall delete the pv

if [ "${#}" -gt 0 ] && [ ${1} == "delete" ]; then
    delete_pv=1
else
    delete_pv=0
fi

for x in $(oc get pv -o json | jq -c '.items[] | select(.status.phase == "Released") | {"pvName": .metadata.name, "namespace": .spec.claimRef.namespace, "name": .spec.claimRef.name}'); do
    ns=$(echo ${x} | jq -r .namespace)
    pvc=$(echo ${x} | jq -r .name)
    pv=$(echo ${x} | jq -r .pvName)
    result=$(oc -n ${ns} get pvc ${pvc} --no-headers 2>&1)
    printf "%s ---> %s\n" "${pv}" "${result}"
    if [ ${delete_pv} == 1 ]; then
        result=$(oc -n ${ns} delete pv ${pv} 2>&1)
        printf "   pv deleted\n" "${pv}"
    fi
done
echo ""

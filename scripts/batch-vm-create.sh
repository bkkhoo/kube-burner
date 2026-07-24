#!/bin/bash

# create vm in batch of KB_NUM_NAMESPACES x KB_VM_PER_NAMESPACE

export KB_VM_CPU="4"
export KB_VM_MEMORY="20Gi"
export KB_NUM_NAMESPACES="6"
export KB_VM_PER_NAMESPACE="5"
export KB_APP_DISK=false
rm /tmp/batch.log

batch_size=$(( ${KB_NUM_NAMESPACES} * ${KB_VM_PER_NAMESPACE} ))
for i in {1..48}; do
  batch_no="$(printf "%02d" $i)"
  start_ip=$(( (${i} + 1) * ${KB_VM_PER_NAMESPACE} ))
  echo "batch ${batch_no} - ${batch_size} vm begin: $(date) ======="
  echo "batch ${batch_no} - ${batch_size} vm begin: $(date)" >> /tmp/batch.log
  export KB_BASE_NAMESPACE="vm-test-${batch_no}"
  export KB_START_IP="${start_ip}"
  rm -rf kube-burner-* collected-metrics/
  export | grep KB_
  time ~/kube-burner init --config vm-load-config.yaml --log-level error
  echo "batch ${batch_no} - ${batch_size} vm end: $(date) ======="
  echo "batch ${batch_no} - ${batch_size} vm end: $(date)" >> /tmp/batch.log
  echo ""
  sleep 1
done

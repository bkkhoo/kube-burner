#!/bin/bash

# delete vm that were created in batches

for i in {1..48}; do
  batch_no="$(printf "%02d" $i)"
  ns="vm-test-${batch_no}-0"
  ~/kube-burner destroy --uuid=$(oc get ns $ns -o jsonpath='{.metadata.labels.kube-burner-uuid}') &
done

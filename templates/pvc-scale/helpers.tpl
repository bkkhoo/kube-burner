{{- define "volumes" -}}
{{- range $i := until $.count }}
{{ printf `- name: zz-pvc-%d-%d
  persistentVolumeClaim:
    claimName: zz-pvc-%d-%d` $.replica $i $.replica $i | indent $.indent }}
{{- end }}
{{- end }}


{{- define "volumeClaimTemplates" -}}
{{- range $i := until $.count }}
{{ printf `- metadata:
    name: zz-pvc-%d
    labels:
      test: kube-burner
      kube-burner.io/job: create-resources
  spec:
    accessModes:
      - ReadWriteOnce
    resources:
      requests:
        storage: %s` $i $.pvcSize | indent $.indent }}
{{- if ne $.storageClass "<none>" }}
{{ printf "    storageClassName: %s" $.storageClass | indent $.indent }}
{{- end }}
{{- end }}
{{- end }}


{{- define "volumeMounts" -}}
{{- range $i := until $.count }}
{{- if $.isStatefulSet }}
{{ printf "- name: zz-pvc-%d" $i | indent $.indent }}
{{- else }}
{{ printf "- name: zz-pvc-%d-%d" $.replica $i | indent $.indent }}
{{- end }}
{{ printf "  mountPath: /var/lib/pvc/volume-%d" $i | indent $.indent }}
{{- end }}
{{- end }}


{{- define "containerScript" -}}
{{- $script := `: "${IO_SIZE_BYTES:=1048576}"
: "${IO_WRITE_PVC:=false}"
: "${IO_SLEEP_MIN:=80}"
: "${IO_SLEEP_MAX:=120}"
handle_sigterm() {
  trap - SIGTERM
  kill -TERM 0 2>/dev/null
  exit 0
}
trap handle_sigterm SIGTERM
write_file() {
  while true; do
    sleep_d=$(shuf -i "${IO_SLEEP_MIN}-${IO_SLEEP_MAX}" -n 1)
    sleep "${sleep_d}"
    for vol in /var/lib/pvc/*; do
      if [ -d "$vol" ]; then
        (
          head -c "${IO_SIZE_BYTES}" /dev/zero > "${vol}/dummy" &&
          sync "${vol}/dummy"
        ) &
      fi
    done
    wait
  done
}
if [ "${IO_WRITE_PVC}" = "true" ]; then
  write_file &
else
  sleep infinity &
fi
CHILD_PID=$!
wait "${CHILD_PID}"` -}}
{{ $script | indent $.indent }}
{{- end }}


{{- define "podSpec" -}}
{{ printf `restartPolicy: Always
containers:
  - name: helios
    image: %s
    imagePullPolicy: IfNotPresent
    env:
      - name: IO_WRITE_PVC
        value: "%v"
      - name: IO_SIZE_BYTES
        value: "%v"
      - name: IO_SLEEP_MIN
        value: "%d"
      - name: IO_SLEEP_MAX
        value: "%d"
    resources:
      requests:
        cpu: 10m
        memory: 32Mi
      limits:
        cpu: 100m
        memory: 128Mi
    securityContext:
      allowPrivilegeEscalation: false
      readOnlyRootFilesystem: true
      runAsNonRoot: true
      seccompProfile:
        type: RuntimeDefault
      capabilities:
        drop:
          - ALL
    command:
      - /bin/sh
      - -c
    args:
      - |` $.containerImage $.ioWritePVC $.ioSizeBytes $.ioSleepMin $.ioSleepMax | indent $.indent }}
{{ template "containerScript" (dict "indent" (add $.indent 8 | int)) }}
{{- if gt $.pvcPerDeployment 0 }}
{{ printf "    volumeMounts:" | indent $.indent }}
{{ template "volumeMounts" (dict "isStatefulSet" $.isStatefulSet "replica" $.replica "count" $.pvcPerDeployment "indent" (add $.indent 6 | int)) }}
{{- if not $.isStatefulSet }}
{{ printf "volumes:" | indent $.indent }}
{{ template "volumes" (dict "replica" $.replica "count" $.pvcPerDeployment "indent" (add $.indent 2 | int)) }}
{{- end }}
{{- end }}
{{- end }}

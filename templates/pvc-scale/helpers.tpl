{{- define "volumes" -}}
{{- range $i := until $.count }}
{{ printf "- name: zz-pvc-%d-%d" $.replica $i | indent $.indent }}
{{ printf "  persistentVolumeClaim:" | indent $.indent }}
{{ printf "    claimName: zz-pvc-%d-%d" $.replica $i | indent $.indent }}
{{- end }}
{{- end }}


{{- define "volumeClaimTemplates" -}}
{{- range $i := until $.count }}
{{ printf "- metadata:" | indent $.indent }}
{{ printf "    name: zz-pvc-%d" $i | indent $.indent }}
{{ printf "    labels:" | indent $.indent }}
{{ printf "      test: kube-burner" | indent $.indent }}
{{ printf "      kube-burner.io/job: create-resources" | indent $.indent }}
{{ printf "  spec:" | indent $.indent }}
{{ printf "    accessModes:" | indent $.indent }}
{{ printf "      - ReadWriteOnce" | indent $.indent }}
{{ printf "    resources:" | indent $.indent }}
{{ printf "      requests:" | indent $.indent }}
{{ printf "        storage: %s" $.pvcSize | indent $.indent }}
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


{{- define "podSpec" -}}
{{ printf "restartPolicy: Always" | indent $.indent }}
{{ printf "containers:" | indent $.indent }}
{{ printf "  - name: helios" | indent $.indent }}
{{ printf "    image: %s" $.containerImage | indent $.indent }}
{{ printf "    imagePullPolicy: IfNotPresent" | indent $.indent }}
{{ printf "    env:" | indent $.indent }}
{{ printf "      - name: IO_SIZE_BYTES" | indent $.indent }}
{{ printf "        value: \"%v\"" $.ioSizeBytes | indent $.indent }}
{{- if eq $.writePVC "true" }}
{{ printf "      - name: SLEEP_DURATION" | indent $.indent }}
{{ printf "        value: \"%d\"" (randInt $.ioSleepMin $.ioSleepMax) | indent $.indent }}
{{- end }}
{{ printf "    command:" | indent $.indent }}
{{ printf "      - /bin/sh" | indent $.indent }}
{{ printf "      - -c" | indent $.indent }}
{{ printf "    args:" | indent $.indent }}
{{ printf "      - |" | indent $.indent }}
{{ printf "        handle_sigterm() {" | indent $.indent }}
{{ printf "          trap - SIGTERM" | indent $.indent }}
{{ printf "          kill -TERM 0 2>/dev/null" | indent $.indent }}
{{ printf "          exit 0" | indent $.indent }}
{{ printf "        }" | indent $.indent }}
{{ printf "        trap handle_sigterm SIGTERM" | indent $.indent }}
{{- if eq $.writePVC "true" }}
{{ printf "        write_file() {" | indent $.indent }}
{{ printf "          : \"${IO_SIZE_BYTES:=1048576}\"" | indent $.indent }}
{{ printf "          : \"${SLEEP_DURATION:=88}\"" | indent $.indent }}
{{ printf "          while true; do" | indent $.indent }}
{{ printf "            sleep \"${SLEEP_DURATION}\"" | indent $.indent }}
{{ printf "            for vol in /var/lib/pvc/*; do" | indent $.indent }}
{{ printf "              if [ -d \"$vol\" ]; then" | indent $.indent }}
{{ printf "                (" | indent $.indent }}
{{ printf "                  head -c \"${IO_SIZE_BYTES}\" /dev/zero > \"${vol}/dummy\" &&" | indent $.indent }}
{{ printf "                  sync \"${vol}/dummy\"" | indent $.indent }}
{{ printf "                ) &" | indent $.indent }}
{{ printf "              fi" | indent $.indent }}
{{ printf "            done" | indent $.indent }}
{{ printf "            wait" | indent $.indent }}
{{ printf "          done" | indent $.indent }}
{{ printf "        }" | indent $.indent }}
{{ printf "        write_file &" | indent $.indent }}
{{- else }}
{{ printf "        sleep infinity &" | indent $.indent }}
{{- end }}
{{ printf "        CHILD_PID=$!" | indent $.indent }}
{{ printf "        wait \"$CHILD_PID\"" | indent $.indent }}
{{ printf "    resources:" | indent $.indent }}
{{ printf "      requests:" | indent $.indent }}
{{ printf "        cpu: 10m" | indent $.indent }}
{{ printf "        memory: 32Mi" | indent $.indent }}
{{ printf "      limits:" | indent $.indent }}
{{ printf "        cpu: 100m" | indent $.indent }}
{{ printf "        memory: 128Mi" | indent $.indent }}
{{ printf "    securityContext:" | indent $.indent }}
{{ printf "      seccompProfile:" | indent $.indent }}
{{ printf "        type: RuntimeDefault" | indent $.indent }}
{{ printf "      allowPrivilegeEscalation: false" | indent $.indent }}
{{ printf "      capabilities:" | indent $.indent }}
{{ printf "        drop:" | indent $.indent }}
{{ printf "          - ALL" | indent $.indent }}
{{ printf "      readOnlyRootFilesystem: true" | indent $.indent }}
{{- if gt $.pvcPerDeployment 0 }}
{{ printf "    volumeMounts:" | indent $.indent }}
{{ template "volumeMounts" (dict "isStatefulSet" $.isStatefulSet "replica" $.replica "count" $.pvcPerDeployment "indent" (add $.indent 6 | int)) }}
{{- if not $.isStatefulSet }}
{{ printf "volumes:" | indent $.indent }}
{{ template "volumes" (dict "replica" $.replica "count" $.pvcPerDeployment "indent" (add $.indent 2 | int)) }}
{{- end }}
{{- end }}
{{- end }}

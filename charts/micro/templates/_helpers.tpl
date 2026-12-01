{{/*
Etiquetas comunes.
*/}}
{{- define "micro.labels" -}}
app: {{ .Values.name }}
app.kubernetes.io/name: {{ .Values.name }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" }}
{{- end }}

{{/*
Selector estable: solo el nombre de la app.
*/}}
{{- define "micro.selectorLabels" -}}
app: {{ .Values.name }}
{{- end }}

{{/*
Tag de la imagen: lo que va después del último ":".
*/}}
{{- define "micro.imageTag" -}}
{{- $parts := splitList ":" .Values.image -}}
{{- if gt (len $parts) 1 -}}
{{- last $parts -}}
{{- else -}}
unknown
{{- end -}}
{{- end }}

{{/*
Variables de entorno: POD_NAME, NODE_NAME y APP_VERSION siempre; después las del values.
*/}}
{{- define "micro.env" -}}
- name: POD_NAME
  valueFrom:
    fieldRef:
      fieldPath: metadata.name
- name: NODE_NAME
  valueFrom:
    fieldRef:
      fieldPath: spec.nodeName
- name: APP_VERSION
  value: {{ .Values.appVersion | default (include "micro.imageTag" .) | quote }}
{{- range .Values.env }}
- name: {{ .name }}
{{- if hasKey . "value" }}
  value: {{ .value | quote }}
{{- end }}
{{- with .valueFrom }}
  valueFrom:
    {{- toYaml . | nindent 4 }}
{{- end }}
{{- end }}
{{- end }}

{{/*
_helpers.tpl - reusable named templates. Files starting with "_" are NOT rendered
as manifests. Call them with: {{ include "web-chart.fullname" . }}
*/}}

{{/* Chart name (can be overridden) */}}
{{- define "web-chart.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/* Full resource name: <release>-<chart>, max 63 chars (a K8s limit) */}}
{{- define "web-chart.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/* Standard labels on every resource */}}
{{- define "web-chart.labels" -}}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version }}
{{ include "web-chart.selectorLabels" . }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/* Selector labels - must never change after install */}}
{{- define "web-chart.selectorLabels" -}}
app.kubernetes.io/name: {{ include "web-chart.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

#!/bin/bash
echo
echo "It typically takes a few minutes to get Argo Workflows ready."
echo
echo "Any problems? Visit the repo to open an issue: https://github.com/argoproj-labs/training-material"
echo

echo "1. Installing Argo Workflows..."

ARGO_WORKFLOWS_VERSION='v4.1.7'

kubectl create ns argo >/dev/null
kubectl create serviceaccount argo-workflow -n argo >/dev/null
kubectl config set-context --current --namespace=argo >/dev/null
kubectl apply --server-side -f https://github.com/argoproj/argo-workflows/releases/download/${ARGO_WORKFLOWS_VERSION}/install.yaml >/dev/null
kubectl apply -f https://raw.githubusercontent.com/argoproj-labs/training-material/main/config/argo-workflows/canary-workflow.yaml >/dev/null
kubectl apply -f https://raw.githubusercontent.com/argoproj-labs/training-material/main/config/argo-workflows/patchpod.yaml >/dev/null
# install.yaml was applied server-side, so this must be too, or kubectl warns about a missing annotation
kubectl apply --server-side -f https://raw.githubusercontent.com/argoproj-labs/training-material/main/config/argo-workflows/workflows-controller-configmap.yaml >/dev/null
cat <<EOF | kubectl apply -f - >/dev/null
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: executor
rules:
  - apiGroups:
      - argoproj.io
    resources:
      - workflowtaskresults
    verbs:
      - create
      - patch
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: argo-executor-binding
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: executor
subjects:
- kind: ServiceAccount
  name: argo-workflow
  namespace: argo
EOF

# MinIO is only needed by scenarios that use artifacts or Argo Events. It is
# heavy for a small Killercoda VM, so those scenarios opt in with MINIO=1.
if [ "${MINIO:-0}" -eq 1 ]; then
	echo "Installing MinIO..."
	kubectl apply -f https://raw.githubusercontent.com/argoproj-labs/training-material/main/config/minio/minio.yaml >/dev/null
fi

echo "2. Installing Argo CLI..."

curl -sLO https://github.com/argoproj/argo-workflows/releases/download/${ARGO_WORKFLOWS_VERSION}/argo-linux-amd64.gz
gunzip argo-linux-amd64.gz
chmod +x argo-linux-amd64
mv ./argo-linux-amd64 /usr/local/bin/argo

echo "3. Starting Argo Server..."

AUTH_MODE=server
if [ "${AUTHCLIENT:-0}" -eq 1 ]; then
	AUTH_MODE=client
fi

echo "Setting Argo Server to ${AUTH_MODE} auth..."
# To reduce confusion when following the courses, we suppress the modals.
kubectl patch deployment \
	argo-server \
	--namespace argo \
	--type='json' \
	-p='[{"op": "replace", "path": "/spec/template/spec/containers/0/args", "value": [
            "server",
            "--auth-mode='"${AUTH_MODE}"'",
            "--secure=false"
    ]},
    {"op": "replace", "path": "/spec/template/spec/containers/0/readinessProbe/httpGet/scheme", "value": "HTTP"},
    {"op": "add", "path": "/spec/template/spec/containers/0/env", "value": [
      { "name": "FIRST_TIME_USER_MODAL", "value": "false" },
      { "name": "FEEDBACK_MODAL", "value": "false" },
      { "name": "NEW_VERSION_MODAL", "value": "false" }
    ]}
    ]' >/dev/null

# Killercoda can be slow to pull images and start pods, so allow plenty of time.
# The controller picks up its configmap without a restart, and the patch above
# already rolls out a new argo-server, so wait for both to finish rolling out.
READY=1

echo "4. Waiting for the Workflow Controller to be available..."
kubectl -n argo rollout status deployment/workflow-controller --timeout=10m >/dev/null || READY=0

echo "5. Waiting for the Argo Server to be available..."
kubectl -n argo rollout status deployment/argo-server --timeout=10m >/dev/null || READY=0

if [ "${MINIO:-0}" -eq 1 ]; then
	echo "6. Waiting for MinIO to be available..."
	kubectl -n argo rollout status deployment/minio --timeout=10m >/dev/null || READY=0
	kubectl -n argo wait job/minio-job --for=condition=complete --timeout=10m >/dev/null || READY=0
fi

echo
if [ "${READY}" -eq 1 ]; then
	echo "Ready"
else
	echo "Argo Workflows is not ready yet. It may still be starting. Check with:"
	echo "  kubectl -n argo get pods"
fi

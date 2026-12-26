#!/bin/bash
# cka-twist.sh - CKA practice questions, "same skill, new twist". Made for the Killercoda CKA playground.
#   ./cka-twist.sh list        all questions
#   ./cka-twist.sh start 5     clean up the previous question, build question 5, start the timer
#   ./cka-twist.sh task 5      show the task again
#   ./cka-twist.sh check 5     grade your solution
#   ./cka-twist.sh clean 5     remove question 5
# Reading the setup functions below spoils the twists. Solve first, read later.

ST=/root/.cka-twist
WORKER=${WORKER:-node01}
MAN=${MAN:-/etc/kubernetes/manifests}
mkdir -p "$ST"
QS="1 2 3 4 5 6 7 9 10 11 12 13 14 15 16 17"

title() { case $1 in
  1) echo "Reuse a PersistentVolume|7";; 2) echo "Helm template|5";; 3) echo "Sidecar|7";;
  4) echo "Resource allocation|10";; 5) echo "HPA|8";; 6) echo "CRDs|5";; 7) echo "PriorityClass|5";;
  9) echo "cri-dockerd|7";; 10) echo "Taints and tolerations|6";; 11) echo "Gateway API|10";;
  12) echo "Ingress|7";; 13) echo "NetworkPolicy|8";; 14) echo "StorageClass|5";;
  15) echo "Broken control plane|15";; 16) echo "NodePort|7";; 17) echo "TLS config|8";; esac; }

# ---------- helpers ----------
k() { kubectl "$@"; }
kq() { kubectl "$@" 2>/dev/null; }
say() { echo "  $*"; }
die() { echo "SETUP PROBLEM: $*" >&2; exit 1; }
mkns() { kq create ns "$1" >/dev/null || die "could not create namespace $1 (is the API server up?)"; }
delns() { kq delete ns "$@" --ignore-not-found --timeout=90s >/dev/null; }
P=0; F=0
pass() { P=$((P+1)); echo "  [PASS] $1"; }
fail() { F=$((F+1)); echo "  [FAIL] $1"; [ -n "$2" ] && echo "         found: $2"; }
eq() { if [ "$2" == "$3" ]; then pass "$1"; else fail "$1" "${2:-nothing}"; fi; }        # desc actual expected
yes() { local d=$1; shift; if "$@" >/dev/null 2>&1; then pass "$d"; else fail "$d"; fi; }  # desc command...
ready() { # desc ns deployment replicas
  local r; kq -n "$2" rollout status deploy "$3" --timeout=60s >/dev/null
  r=$(kq -n "$2" get deploy "$3" -o jsonpath='{.status.readyReplicas}/{.status.replicas}')
  eq "$1" "$r" "$4/$4"; }
mcpu() { case $1 in "") echo 0;; *m) echo "${1%m}";; *) awk -v v="$1" 'BEGIN{printf "%d", v*1000}';; esac; }
kib() { local n=${1%%[A-Za-z]*}; case $1 in "") echo 0;; *Ki) echo "$n";; *Mi) echo $((n*1024));;
  *Gi) awk -v v="$n" 'BEGIN{printf "%d", v*1048576}';; *M) echo $((n*1000000/1024));; *k) echo $((n*1000/1024));;
  *G) awk -v v="$n" 'BEGIN{printf "%d", v*1000000000/1024}';; *) echo $((n/1024));; esac; }
nodeip() { kq get node "$1" -o jsonpath='{.status.addresses[?(@.type=="InternalIP")].address}'; }

# ---------- 1 PV ----------
setup_1() { mkns ledger
k apply -f - >/dev/null <<EOF
apiVersion: v1
kind: PersistentVolume
metadata: {name: ledger-pv}
spec:
  capacity: {storage: 300Mi}
  accessModes: [ReadWriteOnce]
  persistentVolumeReclaimPolicy: Retain
  hostPath: {path: /srv/ledger, type: DirectoryOrCreate}
EOF
cat > /root/ledger-deploy.yaml <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: ledger
  namespace: ledger
spec:
  replicas: 1
  selector:
    matchLabels: {app: ledger}
  template:
    metadata:
      labels: {app: ledger}
    spec:
      containers:
      - name: ledger
        image: busybox:stable
        command: ["/bin/sh", "-c", "date >> /data/ledger.log; exec sleep 86400"]
        volumeMounts:
        - name: data
          mountPath: /data
      volumes:
      - name: data
        persistentVolumeClaim:
          claimName: ""
EOF
}
task_1() { cat <<'EOF'
The Deployment "ledger" in namespace "ledger" was deleted by accident. Its data is still
on the PersistentVolume "ledger-pv", which was retained.

1. Create a PersistentVolumeClaim named "ledger" in namespace "ledger":
   access mode ReadWriteOnce, storage 300Mi. It must use the existing volume ledger-pv.
2. Edit /root/ledger-deploy.yaml so the Deployment uses that claim, and apply it.
3. Make sure the Deployment is running and stable.

Do not modify the PersistentVolume.
EOF
}
check_1() {
  eq "PVC ledger is bound to ledger-pv" "$(kq -n ledger get pvc ledger -o jsonpath='{.status.phase} {.spec.volumeName}')" "Bound ledger-pv"
  eq "PVC access mode and size" "$(kq -n ledger get pvc ledger -o jsonpath='{.spec.accessModes[0]} {.spec.resources.requests.storage}')" "ReadWriteOnce 300Mi"
  eq "PV was not modified (no class, Retain)" "$(kq get pv ledger-pv -o jsonpath='[{.spec.storageClassName}] {.spec.persistentVolumeReclaimPolicy}')" "[] Retain"
  eq "Deployment uses the claim" "$(kq -n ledger get deploy ledger -o jsonpath='{.spec.template.spec.volumes[*].persistentVolumeClaim.claimName}')" ledger
  ready "Deployment is ready" ledger ledger 1; }
clean_1() { delns ledger; kq delete pv ledger-pv --ignore-not-found --timeout=30s >/dev/null; rm -f /root/ledger-deploy.yaml; }

# ---------- 2 Helm ----------
setup_2() { command -v helm >/dev/null || die "helm is not installed here"; helm repo remove rollrepo >/dev/null 2>&1; rm -f /root/rollouts.yaml; }
task_2() { cat <<'EOF'
Prepare a manifest for Argo Rollouts with Helm. The CRDs are already managed by another team.

1. Add the Helm repository https://argoproj.github.io/argo-helm with the name "rollrepo".
2. Create a namespace called "rollouts".
3. Render the chart "argo-rollouts", version 2.44.1, with release name "rollouts"
   for the namespace "rollouts":
   - the output must not contain any CRDs
   - the controller must run with 3 replicas
4. Save the result to /root/rollouts.yaml. Do not deploy anything.
EOF
}
check_2() { local f=/root/rollouts.yaml
  yes "Repository rollrepo is configured" bash -c "helm repo list 2>/dev/null | grep -Eq '^rollrepo[[:space:]]+https://argoproj.github.io/argo-helm/?[[:space:]]*$'"
  yes "Namespace rollouts exists" kubectl get ns rollouts
  if [ ! -s $f ]; then fail "$f exists and is not empty"; return; fi; pass "$f exists and is not empty"
  yes "Chart version is 2.44.1" grep -q 'argo-rollouts-2.44.1' $f
  yes "Release name is rollouts" grep -Eq 'app.kubernetes.io/instance: "?rollouts"?$' $f
  eq "Number of CRDs in the file" "$(grep -c '^kind: CustomResourceDefinition' $f)" 0
  eq "Controller replicas" "$(awk '/^---/{d=0;c=0} /^kind: Deployment/{d=1} /component: rollouts-controller/{c=1} d&&/^  replicas:/{r=$2} d&&c&&r!=""{print r; exit}' $f)" 3
  yes "Resources are rendered for namespace rollouts" grep -Eq '^  namespace: "?rollouts"?$' $f
  eq "Nothing was deployed" "$(kq -n rollouts get deploy -o name | wc -l)" 0; }
clean_2() { delns rollouts; rm -f /root/rollouts.yaml; helm repo remove rollrepo >/dev/null 2>&1; }

# ---------- 3 Sidecar ----------
setup_3() { mkns orders
k apply -f - >/dev/null <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata: {name: orders, namespace: orders}
spec:
  replicas: 1
  selector:
    matchLabels: {app: orders}
  template:
    metadata:
      labels: {app: orders}
    spec:
      terminationGracePeriodSeconds: 2
      containers:
      - name: orders
        image: busybox:stable
        command: ["/bin/sh", "-c", "mkdir -p /var/log/orders; i=0; while true; do i=$((i+1)); echo \"order $i accepted\" >> /var/log/orders/orders.log; sleep 3; done"]
EOF
}
task_3() { cat <<'EOF'
The Deployment "orders" in namespace "orders" writes its log to /var/log/orders/orders.log.

Add a log container to its pods:
1. Name "log-shipper", image busybox:stable, running this command:
     /bin/sh -c "tail -n+1 -F /var/log/orders/orders.log"
2. It must be started BEFORE the orders container and keep running for as long as
   the pod lives.
3. Share the log directory /var/log/orders through a volume that lives as long as the pod.
   The log-shipper must not be able to write to it.

Do not change the existing container's name, image or command.
EOF
}
check_3() { local b='.spec.template.spec' v m
  eq "log-shipper starts before the app and keeps running" "$(kq -n orders get deploy orders -o jsonpath="{$b.initContainers[?(@.name=='log-shipper')].restartPolicy}")" Always
  eq "log-shipper image" "$(kq -n orders get deploy orders -o jsonpath="{$b.initContainers[?(@.name=='log-shipper')].image}{$b.containers[?(@.name=='log-shipper')].image}")" busybox:stable
  m="volumeMounts[?(@.mountPath=='/var/log/orders')]"
  v=$(kq -n orders get deploy orders -o jsonpath="{$b.containers[?(@.name=='orders')].$m.name}")
  eq "Both containers mount the same volume" "$(kq -n orders get deploy orders -o jsonpath="{$b.initContainers[?(@.name=='log-shipper')].$m.name}{$b.containers[?(@.name=='log-shipper')].$m.name}")" "${v:-a volume in the orders container}"
  yes "The volume is an emptyDir" bash -c "kubectl -n orders get deploy orders -o jsonpath=\"{$b.volumes[?(@.name=='$v')]}\" | grep -q emptyDir"
  eq "log-shipper mount is read-only" "$(kq -n orders get deploy orders -o jsonpath="{$b.initContainers[?(@.name=='log-shipper')].$m.readOnly}{$b.containers[?(@.name=='log-shipper')].$m.readOnly}")" true
  ready "Deployment is ready" orders orders 1
  yes "log-shipper prints the order log" bash -c "kubectl -n orders logs deploy/orders -c log-shipper --tail=5 | grep -q accepted"; }
clean_3() { delns orders; }

# ---------- 4 Resources ----------
setup_4() { mkns capacity
k apply -f - >/dev/null <<EOF
apiVersion: apps/v1
kind: Deployment
metadata: {name: node-agent, namespace: capacity}
spec:
  selector:
    matchLabels: {app: node-agent}
  template:
    metadata:
      labels: {app: node-agent}
    spec:
      nodeSelector: {kubernetes.io/hostname: $WORKER}
      terminationGracePeriodSeconds: 1
      containers:
      - name: agent
        image: busybox:stable
        command: ["sleep", "86400"]
        resources:
          requests: {cpu: 200m, memory: 200Mi}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: shop, namespace: capacity}
spec:
  replicas: 3
  selector:
    matchLabels: {app: shop}
  template:
    metadata:
      labels: {app: shop}
    spec:
      nodeSelector: {kubernetes.io/hostname: $WORKER}
      terminationGracePeriodSeconds: 1
      initContainers:
      - name: prepare
        image: busybox:stable
        command: ["sh", "-c", "sleep 2"]
      containers:
      - name: shop
        image: nginx
EOF
}
task_4() { cat <<EOF
The Deployment "shop" in namespace "capacity" runs 3 pods on node $WORKER, together with
other workloads. Its pods have no resource settings.

1. Scale shop down to 0 replicas.
2. Set CPU and memory for the pods so that all 3 get the same share of what is really
   available on $WORKER:
   - with everything running, at least 10% of the node's allocatable CPU and memory
     must stay unrequested
   - do not waste capacity: each pod should get at least 70% of the largest possible share
3. Requests and limits must be equal, and the init container and the main container
   must use exactly the same values.
4. Scale back to 3 replicas. All pods must be running.

Do not change the other workloads on the node.
EOF
}
check_4() { local b='.spec.template.spec' i m d ac am tc tm rc rm on mc mm
  i=$(kq -n capacity get deploy shop -o jsonpath="{$b.initContainers[0].resources.requests.cpu} {$b.initContainers[0].resources.requests.memory} {$b.initContainers[0].resources.limits.cpu} {$b.initContainers[0].resources.limits.memory}")
  m=$(kq -n capacity get deploy shop -o jsonpath="{$b.containers[0].resources.requests.cpu} {$b.containers[0].resources.requests.memory} {$b.containers[0].resources.limits.cpu} {$b.containers[0].resources.limits.memory}")
  set -- $m
  if [ $# -ne 4 ]; then fail "CPU and memory requests and limits are set on the main container" "$m"; return; fi
  eq "Init and main container use the same values" "$i" "$m"
  eq "Requests equal limits" "$1 $2" "$3 $4"
  ready "3 pods are running" capacity shop 3
  on=$(kq -n capacity get pods -l app=shop --field-selector=status.phase=Running -o jsonpath='{range .items[*]}{.spec.nodeName}{"\n"}{end}' | grep -c "^$WORKER$")
  eq "All 3 run on $WORKER" "$on" 3
  eq "node-agent is unchanged" "$(kq -n capacity get deploy node-agent -o jsonpath='{.spec.replicas} {.spec.template.spec.containers[0].resources.requests.cpu} {.spec.template.spec.containers[0].resources.requests.memory}')" "1 200m 200Mi"
  [ "$on" == 3 ] || { fail "Share of the node (needs all 3 pods running first)"; return; }
  d=$(kq describe node "$WORKER" | sed -n '/^Allocated resources/,/^Events/p')
  ac=$(mcpu "$(kq get node "$WORKER" -o jsonpath='{.status.allocatable.cpu}')"); am=$(kib "$(kq get node "$WORKER" -o jsonpath='{.status.allocatable.memory}')")
  tc=$(mcpu "$(echo "$d" | awk '$1=="cpu"{print $2}')"); tm=$(kib "$(echo "$d" | awk '$1=="memory"{print $2}')")
  rc=$(mcpu "$1"); rm=$(kib "$2")
  mc=$(( (ac*9/10 - (tc-3*rc)) / 3 )); mm=$(( (am*9/10 - (tm-3*rm)) / 3 ))
  if [ $rc -le $mc ]; then pass "At least 10% CPU stays free"; else fail "At least 10% CPU stays free" "${tc}m of ${ac}m requested"; fi
  if [ $rm -le $mm ]; then pass "At least 10% memory stays free"; else fail "At least 10% memory stays free" "$((tm/1024))Mi of $((am/1024))Mi requested"; fi
  if [ $rc -ge $((mc*7/10)) ]; then pass "CPU share is large enough"; else fail "CPU share is large enough" "$1 per pod"; fi
  if [ $rm -ge $((mm*7/10)) ]; then pass "Memory share is large enough"; else fail "Memory share is large enough" "$2 per pod"; fi; }
clean_4() { delns capacity; }

# ---------- 5 HPA ----------
setup_5() { mkns scaling
if ! kq -n kube-system get deploy metrics-server >/dev/null; then
  say "installing metrics-server..."
  k apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml >/dev/null || die "metrics-server download failed"
  k -n kube-system patch deploy metrics-server --type=json -p='[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]' >/dev/null
fi
k apply -f - >/dev/null <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata: {name: storefront, namespace: scaling}
spec:
  replicas: 1
  selector:
    matchLabels: {app: storefront}
  template:
    metadata:
      labels: {app: storefront}
    spec:
      containers:
      - name: web
        image: httpd
EOF
kq -n kube-system rollout status deploy metrics-server --timeout=120s >/dev/null || say "note: metrics-server is not ready yet, give it a minute"; }
task_5() { cat <<'EOF'
Create a HorizontalPodAutoscaler named "storefront-scaler" in namespace "scaling".

1. It targets the existing Deployment "storefront".
2. Target: 60% average CPU utilisation.
3. Minimum 2 pods, maximum 6 pods.
4. Scaling down: stabilisation window of 45 seconds.
5. Scaling up: add at most 2 pods per 60 seconds. This must be the only scale-up policy.
6. The HPA must show a real CPU percentage, not <unknown>. You may change the Deployment
   if that is necessary.
EOF
}
check_5() { local h="kq -n scaling get hpa storefront-scaler -o"
  eq "HPA targets the Deployment" "$($h jsonpath='{.spec.scaleTargetRef.kind}/{.spec.scaleTargetRef.name}')" Deployment/storefront
  eq "CPU target" "$($h jsonpath="{.spec.metrics[?(@.resource.name=='cpu')].resource.target.averageUtilization}")" 60
  eq "Min / max" "$($h jsonpath='{.spec.minReplicas}/{.spec.maxReplicas}')" 2/6
  eq "Scale-down window" "$($h jsonpath='{.spec.behavior.scaleDown.stabilizationWindowSeconds}')" 45
  eq "Scale-up policy" "$($h jsonpath='{range .spec.behavior.scaleUp.policies[*]}{.type} {.value} {.periodSeconds};{end}')" "Pods 2 60;"
  eq "Only one HPA in the namespace" "$(kq -n scaling get hpa -o name | wc -l)" 1
  local u; u=$($h jsonpath="{.status.currentMetrics[?(@.resource.name=='cpu')].resource.current.averageUtilization}")
  if [[ $u =~ ^[0-9]+$ ]]; then pass "HPA reads the CPU usage ($u%)"; else fail "HPA reads the CPU usage (can take 1-2 minutes)" "<unknown>"; fi; }
clean_5() { delns scaling; }

# ---------- 6 CRDs ----------
crd() { # plural kind group description
cat <<EOF
---
apiVersion: apiextensions.k8s.io/v1
kind: CustomResourceDefinition
metadata: {name: $1.$3}
spec:
  group: $3
  scope: Namespaced
  names: {plural: $1, singular: ${1%s}, kind: $2}
  versions:
  - name: v1
    served: true
    storage: true
    schema:
      openAPIV3Schema:
        type: object
        properties:
          spec:
            type: object
            properties:
              retention:
                type: object
                description: "$4"
                properties:
                  days: {type: integer, description: "Number of days."}
                  keepLast: {type: integer, description: "Number of copies."}
EOF
}
CRDS="backups.vault.twist.io restores.vault.twist.io schedules.vault.twist.io backups.archive.twist.io snapshots.vaultkeeper.twist.io"
setup_6() { { crd backups Backup vault.twist.io "How long the vault keeps a finished backup."
  crd restores Restore vault.twist.io "Unused."; crd schedules Schedule vault.twist.io "Unused."
  crd backups Backup archive.twist.io "How long the old archive kept a backup."
  crd snapshots Snapshot vaultkeeper.twist.io "Unused."; } | k apply -f - >/dev/null || die "CRDs were not created"
  rm -f /root/vault-crds.txt /root/retention.txt; k wait --for=condition=Established crd $CRDS --timeout=30s >/dev/null; }
task_6() { cat <<'EOF'
Several products have installed CustomResourceDefinitions in this cluster.

1. Write the names of all CRDs that belong to the API group "vault.twist.io" to
   /root/vault-crds.txt. Only the names, one per line, no header and no other columns.
2. Using kubectl, extract the documentation of the "retention" field in the specification
   of the Backup custom resource of the group "vault.twist.io", and save it to
   /root/retention.txt.
EOF
}
check_6() {
  eq "CRD list is exact" "$(sed 's#^customresourcedefinition.apiextensions.k8s.io/##; s/[[:space:]]*$//; /^$/d' /root/vault-crds.txt 2>/dev/null | sort | tr '\n' ' ')" "backups.vault.twist.io restores.vault.twist.io schedules.vault.twist.io "
  yes "retention.txt describes the retention field" grep -Eq '^FIELD: +retention' /root/retention.txt
  eq "It is from the right API group" "$(awk '/^GROUP:/{print $2}' /root/retention.txt 2>/dev/null)" vault.twist.io; }
clean_6() { kq delete crd $CRDS --ignore-not-found --timeout=60s >/dev/null; rm -f /root/vault-crds.txt /root/retention.txt; }

# ---------- 7 PriorityClass ----------
setup_7() { mkns reporting
k apply -f - >/dev/null <<'EOF'
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata: {name: batch-low}
value: 500
---
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata: {name: web-tier}
value: 120000
---
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata: {name: platform-critical}
value: 90000
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: report-runner, namespace: reporting}
spec:
  replicas: 2
  selector:
    matchLabels: {app: report-runner}
  template:
    metadata:
      labels: {app: report-runner}
    spec:
      priorityClassName: batch-low
      terminationGracePeriodSeconds: 1
      containers:
      - name: runner
        image: busybox:stable
        command: ["sleep", "86400"]
EOF
}
task_7() { cat <<'EOF'
1. Create a PriorityClass named "reporting-high". Its value must be exactly one less than
   the highest user-defined PriorityClass in the cluster.
2. Pods with this class must wait for free resources. They must never evict other pods.
3. It must not become the default class.
4. Change the existing Deployment "report-runner" in namespace "reporting" to use it.
   Do not delete and recreate the Deployment.
EOF
}
check_7() {
  eq "Value" "$(kq get pc reporting-high -o jsonpath='{.value}')" 119999
  eq "Never evicts other pods" "$(kq get pc reporting-high -o jsonpath='{.preemptionPolicy}')" Never
  yes "Class exists and is not the default" bash -c "kubectl get pc reporting-high >/dev/null && [ \"\$(kubectl get pc reporting-high -o jsonpath='{.globalDefault}')\" != true ]"
  eq "Deployment uses the class" "$(kq -n reporting get deploy report-runner -o jsonpath='{.spec.template.spec.priorityClassName}')" reporting-high
  eq "Deployment was not recreated" "$(kq -n reporting get deploy report-runner -o jsonpath='{.metadata.uid}')" "$(cat $ST/q7.uid 2>/dev/null)"
  ready "Deployment is ready" reporting report-runner 2
  eq "Running pods have the new priority" "$(kq -n reporting get pods -l app=report-runner --field-selector=status.phase=Running -o jsonpath='{range .items[*]}{.spec.priority}{"\n"}{end}' | sort -u | tr '\n' ' ')" "119999 "; }
clean_7() { delns reporting; kq delete pc batch-low web-tier platform-critical reporting-high --ignore-not-found >/dev/null; }

# ---------- 9 cri-dockerd ----------
setup_9() { dpkg -s cri-dockerd >/dev/null 2>&1 && dpkg -P cri-dockerd >/dev/null 2>&1
  ls /etc/sysctl.d > $ST/q9.files; sysctl -n net.netfilter.nf_conntrack_max > $ST/q9.ct 2>/dev/null
  printf '# tuning from the previous admin\nnet.netfilter.nf_conntrack_max = 65536\n' > /etc/sysctl.d/zz-legacy-tuning.conf
  modprobe br_netfilter 2>/dev/null; sysctl -w net.bridge.bridge-nf-call-ip6tables=0 >/dev/null 2>&1
  [ -s /root/cri-dockerd-twist.deb ] || wget -q https://github.com/Mirantis/cri-dockerd/releases/download/v0.3.20/cri-dockerd_0.3.20.3-0.debian-bullseye_amd64.deb -O /root/cri-dockerd-twist.deb || die "package download failed"; }
task_9() { cat <<'EOF'
Prepare this node (controlplane) for cri-dockerd.

1. Install the package /root/cri-dockerd-twist.deb.
2. The service cri-docker must be running now and also start after a reboot.
3. Set these kernel parameters now, and make sure they still have these values
   AFTER A REBOOT:
     net.bridge.bridge-nf-call-ip6tables = 1
     net.ipv4.ip_forward                 = 1
     net.netfilter.nf_conntrack_max      = 196608

Do not reboot the node. The check simulates it by loading all sysctl files again.
EOF
}
check_9() { local x
  yes "Package is installed" bash -c "dpkg -s cri-dockerd | grep -q 'Status: install ok installed'"
  eq "Service is running" "$(systemctl is-active cri-docker 2>/dev/null)" active
  eq "Service starts at boot" "$(systemctl is-enabled cri-docker 2>/dev/null)" enabled
  for x in net.bridge.bridge-nf-call-ip6tables=1 net.ipv4.ip_forward=1 net.netfilter.nf_conntrack_max=196608; do
    eq "Now: $x" "$(sysctl -n ${x%=*} 2>/dev/null)" "${x#*=}"; done
  sysctl --system >/dev/null 2>&1
  for x in net.bridge.bridge-nf-call-ip6tables=1 net.ipv4.ip_forward=1 net.netfilter.nf_conntrack_max=196608; do
    eq "After reboot: $x" "$(sysctl -n ${x%=*} 2>/dev/null)" "${x#*=}"; done
  yes "The three parameters are written in /etc/sysctl.d or /etc/sysctl.conf" bash -c "for p in net.bridge.bridge-nf-call-ip6tables net.ipv4.ip_forward net.netfilter.nf_conntrack_max; do grep -Eqs \"^[[:space:]]*\$p[[:space:]]*=\" /etc/sysctl.d/*.conf /etc/sysctl.conf || exit 1; done"; }
clean_9() { local f; dpkg -P cri-dockerd >/dev/null 2>&1; rm -f /etc/sysctl.d/zz-legacy-tuning.conf
  if [ -f $ST/q9.files ]; then for f in $(ls /etc/sysctl.d); do grep -qx "$f" $ST/q9.files || rm -f "/etc/sysctl.d/$f"; done; fi
  [ -s $ST/q9.ct ] && sysctl -w net.netfilter.nf_conntrack_max="$(cat $ST/q9.ct)" >/dev/null 2>&1; return 0; }

# ---------- 10 Taints ----------
setup_10() { mkns gpu; k taint node "$WORKER" maintenance=true:NoSchedule --overwrite >/dev/null || die "could not taint $WORKER"; }
task_10() { cat <<EOF
1. The maintenance on node $WORKER is finished. Remove its "maintenance" taint.
2. Reserve $WORKER for special workloads: add a taint with key "tier", value "gpu" and
   effect NoSchedule.
3. Create a pod named "trainer" with image nginx in namespace "gpu":
   - it tolerates exactly this taint (key, value and effect) and no other custom taints
   - it can ONLY ever run on $WORKER, even if more nodes join the cluster later
EOF
}
check_10() { local t g
  t=$(kq get node "$WORKER" -o jsonpath='{range .spec.taints[*]}{.key}={.value}:{.effect}{"\n"}{end}')
  yes "Maintenance taint is gone" bash -c "! grep -q '^maintenance' <<<'$t'"
  yes "Taint tier=gpu:NoSchedule is set" grep -qx 'tier=gpu:NoSchedule' <<<"$t"
  eq "Pod tolerates exactly this taint" "$(kq -n gpu get pod trainer -o jsonpath='{range .spec.tolerations[*]}{.key}|{.operator}|{.value}|{.effect}{"\n"}{end}' | grep -v '^node.kubernetes.io/' | sed 's/^tier||/tier|Equal|/' | tr '\n' ' ')" "tier|Equal|gpu|NoSchedule "
  g=$(kq -n gpu get pod trainer -o jsonpath='{.spec.nodeSelector}{.spec.affinity.nodeAffinity.requiredDuringSchedulingIgnoredDuringExecution}')
  if [ -z "$g" ] && ! kq -n gpu get events --field-selector "involvedObject.uid=$(kq -n gpu get pod trainer -o jsonpath='{.metadata.uid}'),reason=Scheduled" -o name | grep -q . && [ -n "$(kq -n gpu get pod trainer -o jsonpath='{.spec.nodeName}')" ]; then g=nodeName; fi
  if [ -n "$g" ]; then pass "Placement on $WORKER is guaranteed"; else fail "Placement on $WORKER is guaranteed" "nothing ties the pod to the node"; fi
  kq -n gpu wait --for=condition=Ready pod/trainer --timeout=60s >/dev/null
  eq "Pod runs on $WORKER" "$(kq -n gpu get pod trainer -o jsonpath='{.status.phase} {.spec.nodeName}')" "Running $WORKER"; }
clean_10() { delns gpu; kq taint node "$WORKER" maintenance- >/dev/null; kq taint node "$WORKER" tier- >/dev/null; return 0; }

# ---------- 11 Gateway API ----------
setup_11() { mkns market
if ! kq get crd gateways.gateway.networking.k8s.io httproutes.gateway.networking.k8s.io >/dev/null; then
  say "installing the Gateway API CRDs..."
  k apply --server-side -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.5.0/standard-install.yaml >/dev/null || die "Gateway API download failed"
  k wait --for=condition=Established crd/gateways.gateway.networking.k8s.io crd/httproutes.gateway.networking.k8s.io crd/gatewayclasses.gateway.networking.k8s.io --timeout=60s >/dev/null; fi
local d; d=$(mktemp -d); openssl req -x509 -nodes -days 365 -newkey rsa:2048 -keyout $d/k -out $d/c -subj "/CN=market.twist.local" >/dev/null 2>&1
k -n market create secret tls market-cert --cert=$d/c --key=$d/k >/dev/null; rm -rf "$d"
k -n market create service clusterip market-web --tcp=80:8080 >/dev/null
k -n market create service clusterip market-api --tcp=8081:8081 >/dev/null
k apply -f - >/dev/null <<'EOF'
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata: {name: twist-class}
spec: {controllerName: example.net/twist-controller}
---
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata: {name: market, namespace: market}
spec:
  tls:
  - hosts: [market.twist.local]
    secretName: market-cert
  rules:
  - host: market.twist.local
    http:
      paths:
      - path: /
        pathType: Prefix
        backend: {service: {name: market-web, port: {number: 80}}}
      - path: /api
        pathType: Prefix
        backend: {service: {name: market-api, port: {number: 8081}}}
      - path: /healthz
        pathType: Exact
        backend: {service: {name: market-api, port: {number: 8081}}}
EOF
}
task_11() { cat <<'EOF'
Migrate the Ingress "market" in namespace "market" to the Gateway API.
The GatewayClass "twist-class" already exists.

1. Create a Gateway named "market-gateway" in namespace "market" with two listeners for
   the hostname market.twist.local:
   - "plain":  HTTP on port 80
   - "secure": HTTPS on port 443, with the same TLS certificate as the Ingress
2. Create an HTTPRoute named "market-route" in the same namespace that keeps ALL routing
   rules of the Ingress (paths, how they match, and backends) for the same hostname.
3. The route must only be reachable through the "secure" listener.
4. Once both exist, delete the old Ingress.

There is no controller for this class, so the status stays Unknown. That is expected.
EOF
}
check_11() { local r p
  p() { kq -n market get gateway market-gateway -o jsonpath="{.spec.listeners[?(@.name=='$1')].protocol} {.spec.listeners[?(@.name=='$1')].port} {.spec.listeners[?(@.name=='$1')].hostname}"; }
  eq "Gateway class" "$(kq -n market get gateway market-gateway -o jsonpath='{.spec.gatewayClassName}')" twist-class
  eq "Listener plain" "$(p plain)" "HTTP 80 market.twist.local"
  eq "Listener secure" "$(p secure)" "HTTPS 443 market.twist.local"
  eq "Certificate" "$(kq -n market get gateway market-gateway -o jsonpath="{.spec.listeners[?(@.name=='secure')].tls.certificateRefs[*].name}")" market-cert
  eq "Route hostname" "$(kq -n market get httproute market-route -o jsonpath='{.spec.hostnames[*]}')" market.twist.local
  eq "Route is attached only to the secure listener" "$(kq -n market get httproute market-route -o jsonpath='{range .spec.parentRefs[*]}{.name}/{.sectionName};{end}')" "market-gateway/secure;"
  # one line per rule: "type value,type value,|service:port;"
  r=$(kq -n market get httproute market-route -o jsonpath='{range .spec.rules[*]}{range .matches[*]}{.path.type} {.path.value},{end}|{range .backendRefs[*]}{.name}:{.port};{end}{"\n"}{end}')
  yes "/ (prefix) goes to market-web:80" grep -Eq '(^|,)PathPrefix /,.*\|market-web:80;$' <<<"$r"
  yes "/api (prefix) goes to market-api:8081" grep -Eq '(^|,)PathPrefix /api,.*\|market-api:8081;$' <<<"$r"
  yes "/healthz (exact) goes to market-api:8081" grep -Eq '(^|,)Exact /healthz,.*\|market-api:8081;$' <<<"$r"
  eq "Old Ingress is deleted" "$(kq -n market get ingress -o name)" ""; }
clean_11() { delns market; kq delete gatewayclass twist-class --ignore-not-found >/dev/null; return 0; }

# ---------- 12 Ingress ----------
setup_12() { mkns edge
k apply -f - >/dev/null <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata: {name: status, namespace: edge}
spec:
  replicas: 1
  selector:
    matchLabels: {app: status}
  template:
    metadata:
      labels: {app: status}
    spec:
      containers:
      - name: status
        image: hashicorp/http-echo:1.0
        args: ["-listen=:5678", "-text=all systems go"]
---
apiVersion: networking.k8s.io/v1
kind: IngressClass
metadata: {name: edge-proxy}
spec: {controller: example.net/edge-proxy}
EOF
}
task_12() { cat <<'EOF'
1. Expose the Deployment "status" in namespace "edge" with a Service named "status-svc":
   type NodePort, Service port 8080. The Service must actually reach the application.
2. Create an Ingress named "status-ing" in the same namespace that sends
   http://status.twist.local/status to this Service (path type Prefix).
3. The Ingress must be handled by the IngressClass that is available in this cluster.

Test the Service with:  curl <NODE-IP>:<NODE-PORT>/status
There is no real ingress controller, so test the Service only.
EOF
}
check_12() { local n
  eq "Service type and port" "$(kq -n edge get svc status-svc -o jsonpath='{.spec.type} {.spec.ports[0].port}')" "NodePort 8080"
  n=$(kq -n edge get svc status-svc -o jsonpath='{.spec.ports[0].nodePort}')
  yes "curl <node-ip>:${n:-?}/status answers" bash -c "curl -s -m 5 $(nodeip "$WORKER"):${n:-1}/status | grep -q 'all systems go'"
  eq "Ingress class" "$(kq -n edge get ing status-ing -o jsonpath='{.spec.ingressClassName}')" edge-proxy
  eq "Ingress rule" "$(kq -n edge get ing status-ing -o jsonpath='{.spec.rules[0].host} {.spec.rules[0].http.paths[0].path} {.spec.rules[0].http.paths[0].pathType}')" "status.twist.local /status Prefix"
  eq "Ingress backend" "$(kq -n edge get ing status-ing -o jsonpath='{.spec.rules[0].http.paths[0].backend.service.name}:{.spec.rules[0].http.paths[0].backend.service.port.number}')" status-svc:8080; }
clean_12() { delns edge; kq delete ingressclass edge-proxy --ignore-not-found >/dev/null; return 0; }

# ---------- 13 NetworkPolicy ----------
np() { # number, from-block, port
cat > /root/netpol/policy-$1.yaml <<EOF
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: np-$1
  namespace: store-api
spec:
  podSelector:
    matchLabels:
      app: api
  policyTypes:
  - Ingress
  ingress:
  - from:
$2
    ports:
    - protocol: TCP
      port: $3
EOF
}
setup_13() { mkns store-front; mkns store-api; local a ns
ns='    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: store-front'
rm -rf /root/netpol; mkdir -p /root/netpol
np 1 "$ns
    - podSelector:
        matchLabels:
          app: web" 80
np 2 "$ns
      podSelector:
        matchLabels:
          role: web" 80
np 3 "$ns" 80
np 4 "$ns
      podSelector:
        matchLabels:
          app: web" 80
np 5 "$ns
      podSelector:
        matchLabels:
          app: web" 8080
for a in web crawler; do cat <<EOF
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: $a, namespace: store-front}
spec:
  selector:
    matchLabels: {app: $a}
  template:
    metadata:
      labels: {app: $a}
    spec:
      terminationGracePeriodSeconds: 1
      containers:
      - name: $a
        image: curlimages/curl
        command: ["sleep", "86400"]
EOF
done | k apply -f - >/dev/null
k apply -f - >/dev/null <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata: {name: api, namespace: store-api}
spec:
  selector:
    matchLabels: {app: api}
  template:
    metadata:
      labels: {app: api}
    spec:
      containers:
      - name: api
        image: nginx
---
apiVersion: v1
kind: Service
metadata: {name: api, namespace: store-api}
spec:
  selector: {app: api}
  ports: [{port: 80, targetPort: 80}]
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: default-deny-ingress, namespace: store-api}
spec:
  podSelector: {}
  policyTypes: [Ingress]
EOF
say "waiting for the pods..."
kq -n store-front rollout status deploy web --timeout=120s >/dev/null; kq -n store-front rollout status deploy crawler --timeout=60s >/dev/null; kq -n store-api rollout status deploy api --timeout=120s >/dev/null; }
task_13() { cat <<'EOF'
All incoming traffic to namespace "store-api" is blocked by the policy
"default-deny-ingress". The Deployment "web" in namespace "store-front" must be able to
reach the Deployment "api" in namespace "store-api".

1. Look at the NetworkPolicy files in /root/netpol.
2. Deploy the ONE file that makes this work in the least permissive way.

Do not change the files, the existing policy, or any labels.

Test with:
  kubectl -n store-front exec deploy/web -- curl -s -m 3 api.store-api
EOF
}
check_13() {
  eq "Policies in store-api" "$(kq -n store-api get netpol -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' | sort | tr '\n' ' ' | sed 's/np-[1235] /WRONG-CHOICE /g')" "default-deny-ingress np-4 "
  eq "Labels are unchanged" "$(kq -n store-front get pods -l app=web -o jsonpath='{.items[0].metadata.labels.role}')$(kq -n store-front get deploy web -o jsonpath='{.spec.template.metadata.labels.role}')" ""
  yes "web can reach api" bash -c "kubectl -n store-front exec deploy/web -- curl -s -m 5 api.store-api | grep -qi nginx"
  if kq -n store-front exec deploy/crawler -- true; then yes "crawler can NOT reach api" bash -c "! kubectl -n store-front exec deploy/crawler -- curl -s -m 4 api.store-api"; else fail "crawler can NOT reach api (crawler pod is not running, cannot test)"; fi; }
clean_13() { delns store-front store-api; rm -rf /root/netpol; }

# ---------- 14 StorageClass ----------
DEF=storageclass.kubernetes.io/is-default-class
defaults() { kq get sc -o jsonpath='{range .items[*]}{.metadata.name} {.metadata.annotations.storageclass\.kubernetes\.io/is-default-class}{"\n"}{end}' | awk '$2=="true"{print $1}'; }
setup_14() { defaults > $ST/q14.default
k apply -f - >/dev/null <<EOF || die "could not create the StorageClass"
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: legacy-gold
  annotations: {$DEF: "true"}
provisioner: example.net/gold
EOF
}
task_14() { cat <<'EOF'
1. Create a StorageClass named "ledger-storage":
   - provisioner rancher.io/local-path
   - a volume is only created once a pod actually needs it
   - when a claim is deleted, the volume and its data must be kept
   - claims can be made larger later
2. Make it the default StorageClass. It must be the only default in the cluster.

Do not delete any existing StorageClass.
EOF
}
check_14() {
  eq "Provisioner" "$(kq get sc ledger-storage -o jsonpath='{.provisioner}')" rancher.io/local-path
  eq "Volume is created on first use" "$(kq get sc ledger-storage -o jsonpath='{.volumeBindingMode}')" WaitForFirstConsumer
  eq "Data is kept" "$(kq get sc ledger-storage -o jsonpath='{.reclaimPolicy}')" Retain
  eq "Claims can grow" "$(kq get sc ledger-storage -o jsonpath='{.allowVolumeExpansion}')" true
  eq "The only default class" "$(defaults | tr '\n' ' ')" "ledger-storage "
  yes "Existing classes are still there" kubectl get sc legacy-gold $(cat $ST/q14.default 2>/dev/null); }
clean_14() { local c; kq delete sc ledger-storage legacy-gold --ignore-not-found >/dev/null
  for c in $(cat $ST/q14.default 2>/dev/null); do kq annotate sc "$c" $DEF=true --overwrite >/dev/null; done; return 0; }

# ---------- 15 Control plane ----------
restore_15() { [ -f $ST/q15/etcd.yaml ] || return 0; cp $ST/q15/*.yaml "$MAN"/; }
setup_15() { local ip old f
  for f in etcd kube-apiserver kube-scheduler; do [ -f "$MAN/$f.yaml" ] || die "$MAN/$f.yaml not found, run this on the control plane"; done
  yes_api || die "the API server must be healthy before this question starts"
  mkdir -p $ST/q15; cp "$MAN"/{etcd,kube-apiserver,kube-scheduler}.yaml $ST/q15/
  ip=$(sed -n 's#.*--advertise-client-urls=https://\([0-9.]*\):.*#\1#p' "$MAN/etcd.yaml"); old="${ip%.*}.250"
  local w; w=$(mktemp -d)
  sed -E 's/scheme: HTTP$/scheme: HTTPS/; s/failureThreshold: 24$/failureThreshold: 3/' "$MAN/etcd.yaml" > $w/etcd.yaml
  sed -E "s#--etcd-servers=.*#--etcd-servers=https://$old:2379#" "$MAN/kube-apiserver.yaml" > $w/kube-apiserver.yaml
  sed -E 's/^( +cpu: ).*/\1"16"/' "$MAN/kube-scheduler.yaml" > $w/kube-scheduler.yaml
  for f in etcd kube-apiserver kube-scheduler; do cmp -s $w/$f.yaml "$MAN/$f.yaml" && { rm -rf "$w"; die "could not prepare $f.yaml, its format is different from what I expect"; }; done
  cat $w/kube-scheduler.yaml > "$MAN/kube-scheduler.yaml"; cat $w/etcd.yaml > "$MAN/etcd.yaml"; cat $w/kube-apiserver.yaml > "$MAN/kube-apiserver.yaml"; rm -rf "$w"
  say "breaking the control plane, this takes about a minute..."; sleep ${WAIT15:-60}; }
yes_api() { [ "$(kubectl get --raw=/readyz --request-timeout=5s 2>/dev/null)" == ok ]; }
task_15() { cat <<'EOF'
This cluster was moved to a new machine. Since then the control plane does not work and
kubectl gets no answer.

1. Find out what is wrong and repair it. Do not assume that there is only one problem.
2. When you are done, all control plane components must be running and stable, and new
   pods must be scheduled and started again.

You are on the control plane node. The certificates are fine. Do not reinstall anything.
EOF
}
check_15() { local h ip s n
  h=$(hostname); ip=$(sed -n 's#.*--advertise-client-urls=https://\([0-9.]*\):.*#\1#p' "$MAN/etcd.yaml")
  yes "API server uses a correct etcd address" grep -Eq -- "--etcd-servers=https://(127.0.0.1|${ip//./\\.}):2379\"?$" "$MAN/kube-apiserver.yaml"
  if ! yes_api; then fail "API server answers (after a correct fix it can take a few minutes)"; say "The remaining checks need the API server."; return; fi
  pass "API server answers"
  for s in etcd kube-apiserver kube-controller-manager kube-scheduler; do
    kq -n kube-system wait --for=condition=Ready pod/$s-$h --timeout=20s >/dev/null
    eq "$s is ready" "$(kq -n kube-system get pod $s-$h -o jsonpath="{.status.conditions[?(@.type=='Ready')].status}")" True; done
  eq "etcd health checks match what etcd serves" "$(grep -c 'scheme: HTTPS' "$MAN/etcd.yaml")" 0
  n="twist-probe-$RANDOM"; kq run $n --image=registry.k8s.io/pause:3.10 --restart=Never >/dev/null
  if kq wait --for=condition=Ready pod/$n --timeout=60s >/dev/null; then pass "A new pod is scheduled and started"; else fail "A new pod is scheduled and started" "$(kq get pod $n -o jsonpath='{.status.phase}')"; fi
  kq delete pod $n --now --wait=false >/dev/null; }
clean_15() { local i; [ -d $ST/q15 ] || return 0; restore_15; systemctl restart kubelet 2>/dev/null
  say "restoring the control plane..."; for i in $(seq 60); do yes_api && break; sleep 5; done
  if yes_api; then rm -rf $ST/q15; else say "The API server is not back yet. Wait, or start a fresh Killercoda session."; fi; }

# ---------- 16 NodePort ----------
setup_16() { mkns catalog; local t r
for t in stable:catalog:2 canary:catalog-canary:1; do IFS=: read -r t n r <<<"$t"; cat <<EOF
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: $n, namespace: catalog}
spec:
  replicas: $r
  selector:
    matchLabels: {app.kubernetes.io/name: catalog, track: $t}
  template:
    metadata:
      labels: {app.kubernetes.io/name: catalog, track: $t}
    spec:
      containers:
      - name: catalog
        image: nginxinc/nginx-unprivileged:stable
EOF
done | k apply -f - >/dev/null
k apply -f - >/dev/null <<'EOF' || die "node port 30090 is already in use"
apiVersion: v1
kind: Service
metadata: {name: catalog-old, namespace: catalog}
spec:
  type: NodePort
  selector: {app: catalog-v0}
  ports: [{port: 80, targetPort: 80, nodePort: 30090}]
EOF
}
task_16() { cat <<'EOF'
The Deployment "catalog" in namespace "catalog" runs a web server that listens on port 8080.

1. Declare this port in the Deployment: port 8080, name "web", protocol TCP.
2. Create a Service named "catalog-svc" of type NodePort:
   - Service port 80, node port 30090, protocol TCP
   - it must refer to the container port by its NAME, not by its number
   - it must only send traffic to the pods of the Deployment "catalog"
3. The Service "catalog-old" is no longer used. You may remove it if it is in your way.
EOF
}
check_16() { local s e
  eq "Port is declared in the Deployment" "$(kq -n catalog get deploy catalog -o jsonpath="{range .spec.template.spec.containers[0].ports[?(@.containerPort==8080)]}{.name} {.containerPort} {.protocol}{end}")" "web 8080 TCP"
  eq "Service type and ports" "$(kq -n catalog get svc catalog-svc -o jsonpath='{.spec.type} {.spec.ports[0].port} {.spec.ports[0].nodePort} {.spec.ports[0].protocol}')" "NodePort 80 30090 TCP"
  eq "Target port is a name" "$(kq -n catalog get svc catalog-svc -o jsonpath='{.spec.ports[0].targetPort}')" web
  ready "Deployment is ready" catalog catalog 2
  s=$(kq -n catalog get pods -l track=stable --field-selector=status.phase=Running -o jsonpath='{range .items[*]}{.status.podIP}{"\n"}{end}' | sort | tr '\n' ' ')
  e=$(kq -n catalog get endpointslices -l kubernetes.io/service-name=catalog-svc -o jsonpath='{range .items[*].endpoints[*]}{.addresses[0]}{"\n"}{end}' | sort | tr '\n' ' ')
  if [ -n "${e// }" ] && [ "$e" == "$s" ]; then pass "Endpoints are exactly the catalog pods"; else fail "Endpoints are exactly the catalog pods" "${e:-no endpoints}"; fi
  yes "curl <node-ip>:30090 answers" bash -c "curl -s -m 5 $(nodeip "$WORKER"):30090 | grep -qi nginx"; }
clean_16() { delns catalog; }

# ---------- 17 TLS ----------
setup_17() { mkns secure-web; sed -i '/secure\.twist\.local/d' /etc/hosts 2>/dev/null
local d; d=$(mktemp -d); openssl req -x509 -nodes -days 365 -newkey rsa:2048 -keyout $d/k -out $d/c -subj "/CN=secure.twist.local" >/dev/null 2>&1
k -n secure-web create secret tls web-cert --cert=$d/c --key=$d/k >/dev/null; rm -rf "$d"
k apply -f - >/dev/null <<'EOF'
apiVersion: v1
kind: ConfigMap
metadata: {name: web-config, namespace: secure-web}
immutable: true
data:
  nginx.conf: |
    events {}
    http {
      server {
        listen 443 ssl;
        ssl_certificate /etc/nginx/tls/tls.crt;
        ssl_certificate_key /etc/nginx/tls/tls.key;
        ssl_protocols TLSv1.2 TLSv1.3;
        location / {
          return 200 "secure twist\n";
        }
      }
    }
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: secure-web, namespace: secure-web}
spec:
  selector:
    matchLabels: {app: secure-web}
  template:
    metadata:
      labels: {app: secure-web}
    spec:
      containers:
      - name: nginx
        image: nginx
        volumeMounts:
        - {name: config, mountPath: /etc/nginx/nginx.conf, subPath: nginx.conf}
        - {name: tls, mountPath: /etc/nginx/tls}
      volumes:
      - name: config
        configMap: {name: web-config}
      - name: tls
        secret: {secretName: web-cert}
---
apiVersion: v1
kind: Service
metadata: {name: secure-web, namespace: secure-web}
spec:
  selector: {app: secure-web}
  ports: [{port: 443, targetPort: 443}]
EOF
}
task_17() { cat <<'EOF'
The Deployment "secure-web" in namespace "secure-web" gets its nginx configuration from a
ConfigMap. It currently accepts TLSv1.2 and TLSv1.3.

1. Change the configuration so that only TLSv1.3 is accepted.
2. The ConfigMap used by the Deployment must be immutable when you are done.
   You may choose its name.
3. Map the IP address of the Service "secure-web" to the name secure.twist.local
   in /etc/hosts.
4. Test:
     curl -k --tls-max 1.2 https://secure.twist.local     (must fail)
     curl -k --tlsv1.3 https://secure.twist.local         (must work)
EOF
}
check_17() { local c ip r13
  kq -n secure-web rollout status deploy secure-web --timeout=60s >/dev/null
  c=$(kq -n secure-web get deploy secure-web -o jsonpath='{.spec.template.spec.volumes[*].configMap.name}')
  eq "ConfigMap in use ($c) only allows TLSv1.3" "$(kq -n secure-web get cm "$c" -o jsonpath='{.data.nginx\.conf}' | awk '/^[[:space:]]*ssl_protocols/{$1="";sub(/^ /,"");print}')" "TLSv1.3;"
  eq "ConfigMap in use is immutable" "$(kq -n secure-web get cm "$c" -o jsonpath='{.immutable}')" true
  ip=$(kq -n secure-web get svc secure-web -o jsonpath='{.spec.clusterIP}')
  eq "/etc/hosts entry" "$(awk '!/^#/{for(i=2;i<=NF;i++) if($i=="secure.twist.local") print $1}' /etc/hosts | tr '\n' ' ')" "$ip "
  r13=$(curl -sk -m 5 --tlsv1.3 https://secure.twist.local 2>/dev/null); eq "TLSv1.3 works" "$r13" "secure twist"
  if [ -z "$r13" ]; then fail "TLSv1.2 is refused (cannot be judged while TLSv1.3 fails too)"; else yes "TLSv1.2 is refused" bash -c "! curl -sk -m 5 --tls-max 1.2 https://secure.twist.local"; fi; }
clean_17() { delns secure-web; sed -i '/secure\.twist\.local/d' /etc/hosts 2>/dev/null; return 0; }

# ---------- main ----------
usage() { sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; }
valid() { [[ " $QS " == *" $1 "* ]] && return 0
  if [ "$1" == 8 ]; then echo "Question 8 (installing a CNI) needs a cluster without a CNI. Do it on your own kubeadm cluster."; else echo "Pick a question: $QS"; fi; exit 1; }
show() { IFS='|' read -r t m <<<"$(title "$1")"; echo; echo "=== Question $1: $t   (target: $m min) ==="; echo; "task_$1"; echo; }
case "$1" in
  list) for q in $QS; do IFS='|' read -r t m <<<"$(title $q)"; r=$(cat $ST/result.$q 2>/dev/null); printf '%3s  %-28s %2s min   %s\n' $q "$t" $m "${r:--}"; done;;
  start) valid "$2"; prev=$(cat $ST/current 2>/dev/null)
    if [ -n "$prev" ] && [ "$prev" != "$2" ]; then echo "Cleaning up question $prev..."; "clean_$prev"; fi
    echo "Setting up question $2..."; "clean_$2" >/dev/null; echo "$2" > $ST/current
    "setup_$2"
    [ "$2" == 7 ] && kq -n reporting get deploy report-runner -o jsonpath='{.metadata.uid}' > $ST/q7.uid
    date +%s > $ST/started; show "$2"; echo "The timer is running. Grade it with: $0 check $2";;
  task) valid "$2"; show "$2";;
  check) valid "$2"; el=""; [ "$(cat $ST/current 2>/dev/null)" == "$2" ] || { echo "Question $2 is not active. Run: $0 start $2"; exit 1; }
    s=$(( $(date +%s) - $(cat $ST/started) )); IFS='|' read -r t m <<<"$(title "$2")"
    echo; echo "=== Checking question $2: $t ==="; "check_$2"; el=$(printf '%d:%02d' $((s/60)) $((s%60)))
    echo; echo "  Score: $P/$((P+F))   Time: $el (target $m:00)"
    [ $F -eq 0 ] && echo "  All correct." || echo "  Not finished yet. Fix it and check again. The timer keeps running."
    echo "$P/$((P+F)) in $el" > $ST/result.$2; [ $F -eq 0 ];;
  clean) valid "$2"; echo "Cleaning up question $2..."; "clean_$2"; [ "$(cat $ST/current 2>/dev/null)" == "$2" ] && rm -f $ST/current; true;;
  *) usage;;
esac

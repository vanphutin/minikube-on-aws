#!/bin/bash
exec > >(tee -a /var/log/minikube-lab-user-data.log) 2>&1
set -uxo pipefail  # removed -e so script continues on non-fatal errors

echo "=== Starting Minikube Bootstrap ==="

# Update packages and install dependencies
dnf update -y
dnf install -y docker conntrack socat jq unzip

# Install AWS CLI v2
echo "Installing AWS CLI v2..."
curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
unzip awscliv2.zip
./aws/install
rm -rf aws awscliv2.zip

# Enable and start Docker
systemctl enable --now docker
usermod -aG docker ec2-user

# Install kubectl
echo "Installing kubectl..."
curl -L -o /usr/local/bin/kubectl "https://dl.k8s.io/release/v1.30.0/bin/linux/amd64/kubectl"
chmod +x /usr/local/bin/kubectl

# Install Minikube
echo "Installing Minikube..."
curl -L -o /tmp/minikube-latest.x86_64.rpm https://storage.googleapis.com/minikube/releases/latest/minikube-latest.x86_64.rpm
dnf install -y /tmp/minikube-latest.x86_64.rpm

# Fetch Public IP using IMDSv2
echo "Fetching Public IP..."
TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")
PUBLIC_IP=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4)
echo "Public IP is: $PUBLIC_IP"

# Wait for Docker to be fully ready before starting Minikube
echo "Waiting for Docker daemon..."
timeout 120 bash -c 'until docker info >/dev/null 2>&1; do sleep 2; done'
echo "Docker is ready."

# Start Minikube as ec2-user (ignore non-zero exit from warnings)
echo "Starting Minikube..."
runuser -l ec2-user -c "minikube start --driver=docker --apiserver-ips=$PUBLIC_IP --embed-certs" || true

# Verify minikube actually came up
echo "Verifying Minikube status..."
runuser -l ec2-user -c "minikube status"

# Configure kubeconfig to use the Public IP
echo "Configuring kubeconfig server address..."
runuser -l ec2-user -c "kubectl config set-cluster minikube --server=https://$PUBLIC_IP:8443"

# Upload kubeconfig to S3 — this is the signal that Terraform waits for
echo "Uploading kubeconfig to S3 bucket ${s3_bucket_name}..."
runuser -l ec2-user -c "aws s3 cp /home/ec2-user/.kube/config s3://${s3_bucket_name}/kubeconfig --region ${aws_region}"
echo "Kubeconfig uploaded successfully."

# Get Minikube IP for socat forwarding
MINIKUBE_IP=$(runuser -l ec2-user -c "minikube ip" 2>/dev/null || echo "192.168.49.2")
echo "Minikube IP is: $MINIKUBE_IP"

# Set up socat port-forwarding: EC2 public ports → minikube VM
cat > /usr/local/bin/socat-forward.sh <<'EOF-OUTER'
#!/bin/bash
until docker info >/dev/null 2>&1; do sleep 5; done
MINIKUBE_IP=$(runuser -l ec2-user -c "minikube ip" 2>/dev/null || echo "192.168.49.2")
echo "Starting socat forwarders to $MINIKUBE_IP..."
/usr/bin/socat TCP-LISTEN:30080,fork,reuseaddr TCP:$MINIKUBE_IP:30080 &
/usr/bin/socat TCP-LISTEN:8443,fork,reuseaddr  TCP:$MINIKUBE_IP:8443  &
wait
EOF-OUTER
chmod +x /usr/local/bin/socat-forward.sh

cat > /etc/systemd/system/socat-forwarder.service <<'EOF-SERVICE'
[Unit]
Description=Socat Port Forwarder for Minikube NodePort & API
After=docker.service

[Service]
Type=simple
User=root
Environment=PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
ExecStart=/usr/local/bin/socat-forward.sh
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF-SERVICE

systemctl daemon-reload
systemctl enable socat-forwarder.service
systemctl start socat-forwarder.service

# Deploy app — NodePort 30080 matches ALB target group
echo "Deploying nginx app on NodePort 30080..."
mkdir -p /home/ec2-user/k8s

cat > /home/ec2-user/k8s/configmap.yaml <<'EOF-CM'
apiVersion: v1
kind: ConfigMap
metadata:
  name: nginx-index-html
data:
  index.html: |
    <!DOCTYPE html>
    <html lang="en">
    <head>
        <meta charset="UTF-8">
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        <title>Hello from Minikube</title>
        <link href="https://fonts.googleapis.com/css2?family=Outfit:wght@400;600&display=swap" rel="stylesheet">
        <style>
            body {
                font-family: 'Outfit', sans-serif;
                background: linear-gradient(135deg, #0f2027 0%, #203a43 50%, #2c5364 100%);
                color: #ffffff;
                display: flex;
                flex-direction: column;
                justify-content: center;
                align-items: center;
                height: 100vh;
                margin: 0;
                overflow: hidden;
            }
            .card {
                background: rgba(255, 255, 255, 0.05);
                backdrop-filter: blur(12px);
                -webkit-backdrop-filter: blur(12px);
                border-radius: 24px;
                padding: 50px 80px;
                box-shadow: 0 8px 32px 0 rgba(0, 0, 0, 0.37);
                border: 1px solid rgba(255, 255, 255, 0.1);
                text-align: center;
                position: relative;
                overflow: hidden;
                animation: fadeInUp 1s cubic-bezier(0.16, 1, 0.3, 1);
            }
            h1 {
                font-size: 3.5rem;
                font-weight: 600;
                margin: 0 0 15px 0;
                background: linear-gradient(135deg, #00c6ff 0%, #0072ff 100%);
                -webkit-background-clip: text;
                -webkit-text-fill-color: transparent;
                letter-spacing: -0.5px;
            }
            p {
                font-size: 1.25rem;
                font-weight: 400;
                color: #b0bec5;
                margin: 0;
            }
            @keyframes fadeInUp {
                from {
                    opacity: 0;
                    transform: translateY(30px);
                }
                to {
                    opacity: 1;
                    transform: translateY(0);
                }
            }
        </style>
    </head>
    <body>
        <div class="card">
            <h1>Hello, World!</h1>
            <p>Welcome to Minikube on AWS</p>
        </div>
    </body>
    </html>
EOF-CM

cat > /home/ec2-user/k8s/deployment.yaml <<'EOF-DEPLOY'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: demo-nginx
spec:
  replicas: 2
  selector:
    matchLabels:
      app: demo-nginx
  template:
    metadata:
      labels:
        app: demo-nginx
    spec:
      containers:
        - name: nginx
          image: nginx:1.27-alpine
          ports:
            - containerPort: 80
          volumeMounts:
            - name: html-volume
              mountPath: /usr/share/nginx/html
          resources:
            requests:
              cpu: "250m"
              memory: "50Mi"
            limits:
              cpu: "500m"
              memory: "256Mi"
      volumes:
        - name: html-volume
          configMap:
            name: nginx-index-html
EOF-DEPLOY

cat > /home/ec2-user/k8s/service.yaml <<'EOF-SVC'
apiVersion: v1
kind: Service
metadata:
  name: demo-nginx
spec:
  type: NodePort
  selector:
    app: demo-nginx
  ports:
    - name: http
      port: 80
      targetPort: 80
      nodePort: 30080
EOF-SVC

chown -R ec2-user:ec2-user /home/ec2-user/k8s

runuser -l ec2-user -c "kubectl apply -f /home/ec2-user/k8s/"
runuser -l ec2-user -c "kubectl rollout status deployment/demo-nginx --timeout=180s" || true

echo "=== Minikube Bootstrap Completed ==="

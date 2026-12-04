#!/bin/bash
dnf install -y nginx
TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
IID=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/instance-id)
AZ=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/placement/availability-zone)
echo "<h1>aws-3tier-ansible</h1><p>Served by $IID in $AZ</p>" > /usr/share/nginx/html/index.html
cat > /etc/nginx/default.d/health.conf <<'EOF'
location = /health { access_log off; default_type text/plain; return 200 "ok\n"; }
EOF
systemctl enable --now nginx

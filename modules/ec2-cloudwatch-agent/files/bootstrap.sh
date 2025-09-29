#!/usr/bin/env bash
set -euo pipefail

# Install CloudWatch Agent (Amazon Linux 2)
yum install -y amazon-cloudwatch-agent

# Write config pushed via user-data placeholder
cat >/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json <<'JSONCFG'
__CW_AGENT_CONFIG_JSON__
JSONCFG

systemctl enable amazon-cloudwatch-agent
/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a fetch-config \
  -m ec2 \
  -c file:/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json \
  -s

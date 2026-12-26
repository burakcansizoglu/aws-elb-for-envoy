#!/bin/bash
set -euo pipefail
export AWS_REGION=eu-west-1
cd "$(dirname "$0")"
umask 077
terraform output -json > .private/outputs.json
phase=$(jq -r '.test_case.value' .private/outputs.json)
[[ "$phase" == before || "$phase" == after ]]
arn=$(jq -r '.proxy_arn.value' .private/outputs.json)
fn=$(jq -r '.probe.value' .private/outputs.json)
sha=$(jq -r '.configuration_sha256.value' .private/outputs.json)
aws elb-proxy get-proxy --proxy-identifier "$arn" \
  --query '{state:status.code,version:proxyVersion,hash:configurationMetadata.configFileHash,ip:networkConfiguration.ipConfiguration.ipAddressingConfiguration.ipv4Addressability}' \
  --output json > ".private/$phase.proxy.json"
jq -e --arg sha "$sha" '.state=="active" and .ip=="internal" and .hash==$sha' ".private/$phase.proxy.json" >/dev/null
echo 'Active · internal · configuration hash matches Terraform'
aws lambda invoke --function-name "$fn" ".private/aws-$phase.json" --output json \
  | jq -e '.StatusCode==200 and (.FunctionError|not)' >/dev/null
python3 check.py "$phase" ".private/aws-$phase.json"

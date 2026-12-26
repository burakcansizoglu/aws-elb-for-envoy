#!/bin/bash
set -euo pipefail
export AWS_REGION=eu-west-1
cd "$(dirname "$0")"
umask 077
mkdir -p .private
if [[ ! -s lab.auto.tfvars ]]; then
  printf 'name = "nxenvoy-%s"\n' "$(openssl rand -hex 4)" >lab.auto.tfvars
fi
: "${TF_VAR_account_id:?Set the approved AWS sandbox account}"
[[ "$(aws sts get-caller-identity --query Account --output text)" == "$TF_VAR_account_id" ]] || exit 1
python3 package_probe.py
case "${1:-}" in
  before) opts=(-var=misroute=true) ;;
  after) opts=(-var=misroute=false) ;;
  destroy) opts=(-destroy) ;;
  *) echo "Use before, after or destroy"; exit 1;;
esac
terraform plan -input=false -no-color "${opts[@]}" -out=".private/$1.tfplan" >".private/$1.plan"
grep -E '(^  # aws_|^Plan:)' ".private/$1.plan"

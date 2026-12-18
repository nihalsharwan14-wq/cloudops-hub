#!/bin/bash
set -e

# Variables (override before running if needed)
RG="${RG:-rg-cloudops-prod}"
LOC="${LOC:-centralindia}"
UNIQUE="${UNIQUE:-ns2601}"
STORAGE_NAME="${STORAGE_NAME:-stcloudops${UNIQUE}}"
KV_NAME="${KV_NAME:-kv-cloudops-${UNIQUE}}"
FUNC_NAME="${FUNC_NAME:-func-cloudops-${UNIQUE}}"

echo "=== 1. Creating Resource Group ==="
az group create \
  --name "$RG" \
  --location "$LOC" \
  --tags Project=CloudOps-Hub Environment=Prod Owner=Portfolio

echo "=== 2. Creating VNet, Subnets & NSG ==="
az network vnet create \
  --resource-group "$RG" \
  --name vnet-cloudops-prod \
  --address-prefixes 10.0.0.0/16 \
  --subnet-name snet-web \
  --subnet-prefixes 10.0.1.0/24

az network vnet subnet create \
  --resource-group "$RG" \
  --vnet-name vnet-cloudops-prod \
  --name snet-data \
  --address-prefixes 10.0.2.0/24

az network vnet subnet create \
  --resource-group "$RG" \
  --vnet-name vnet-cloudops-prod \
  --name AzureBastionSubnet \
  --address-prefixes 10.0.3.0/26

az network nsg create --resource-group "$RG" --name nsg-web
az network nsg rule create \
  --resource-group "$RG" \
  --nsg-name nsg-web \
  --name Allow-HTTP-Inbound \
  --priority 100 \
  --direction Inbound \
  --access Allow \
  --protocol Tcp \
  --destination-port-ranges 80

az network vnet subnet update \
  --resource-group "$RG" \
  --vnet-name vnet-cloudops-prod \
  --name snet-web \
  --network-security-group nsg-web

echo "=== 3. Creating SSH Key (if missing) & 2 Web VMs ==="
mkdir -p ~/.ssh
if [ ! -f ~/.ssh/id_rsa_cloudops ]; then
  ssh-keygen -t rsa -b 4096 -f ~/.ssh/id_rsa_cloudops -N ""
fi

for VM in vm-web-01 vm-web-02; do
  az vm create \
    --resource-group "$RG" \
    --name "$VM" \
    --image Ubuntu2204 \
    --size Standard_B2ts_v2 \
    --zone 1 \
    --vnet-name vnet-cloudops-prod \
    --subnet snet-web \
    --public-ip-address "" \
    --nsg "" \
    --admin-username azureuser \
    --ssh-key-values "$(cat ~/.ssh/id_rsa_cloudops.pub)"
done

echo "=== 4. Creating Standard Load Balancer & Attaching VMs ==="
az network public-ip create \
  --resource-group "$RG" \
  --name pip-lb-cloudops \
  --sku Standard \
  --allocation-method Static

az network lb create \
  --resource-group "$RG" \
  --name lb-cloudops-prod \
  --sku Standard \
  --public-ip-address pip-lb-cloudops \
  --frontend-ip-name fe-web \
  --backend-pool-name be-web-pool

az network lb probe create \
  --resource-group "$RG" \
  --lb-name lb-cloudops-prod \
  --name probe-http-80 \
  --protocol Tcp \
  --port 80 \
  --interval 5 \
  --threshold 2

az network lb rule create \
  --resource-group "$RG" \
  --lb-name lb-cloudops-prod \
  --name rule-http-80 \
  --protocol Tcp \
  --frontend-port 80 \
  --backend-port 80 \
  --frontend-ip-name fe-web \
  --backend-pool-name be-web-pool \
  --probe-name probe-http-80

for VM in vm-web-01 vm-web-02; do
  NIC_ID=$(az vm show -g "$RG" -n "$VM" --query "networkProfile.networkInterfaces[0].id" -o tsv)
  NIC_NAME=$(basename "$NIC_ID")
  IPCONFIG_NAME=$(az network nic ip-config list -g "$RG" --nic-name "$NIC_NAME" --query "[0].name" -o tsv)
  az network nic ip-config address-pool add \
    -g "$RG" \
    --nic-name "$NIC_NAME" \
    --ip-config-name "$IPCONFIG_NAME" \
    --lb-name lb-cloudops-prod \
    --address-pool be-web-pool
done

echo "=== 5. Configuring Nginx on Both VMs via Run Command ==="
for VM in vm-web-01 vm-web-02; do
  az vm run-command invoke \
    -g "$RG" \
    -n "$VM" \
    --command-id RunShellScript \
    --scripts "apt update -y && apt install -y nginx && echo '<h1>CloudOps Hub - Served by $VM</h1>' > /var/www/html/index.html && systemctl enable --now nginx"
done

echo "=== 6. Deployment Complete! ==="
LB_IP=$(az network public-ip show -g "$RG" -n pip-lb-cloudops --query ipAddress -o tsv)
echo "Open in browser: http://$LB_IP"

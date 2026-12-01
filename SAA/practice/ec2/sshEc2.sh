#!/bin/bash

KEY_FILE="$(pwd)/../credentials/ec2Tutorial.pem"
echo "Using key file: $KEY_FILE"
EC2_USER="ec2-user"
EC2_IP="3.107.84.176"

ssh -i "$KEY_FILE" "$EC2_USER@$EC2_IP"

# Check if the SSH command was successful
if [ $? -ne 0 ]; then
  echo "Failed to connect to $EC2_IP"
  exit 1
fi
echo "Successfully connected to $EC2_IP"
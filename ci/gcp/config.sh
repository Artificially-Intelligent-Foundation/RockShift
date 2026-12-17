# Shared settings of the GCP CI (sourced by the scripts in this folder).
PROJECT=mars-gfs-canary-test
REGION=asia-southeast1
ZONE=asia-southeast1-b
SUBNET=osd-ci              # its own VPC "osd-ci": no ingress rule, so nothing reaches the VMs
MACHINE=n2-standard-4
DISK_GB=80
IMAGE_FAMILY=osd-ci-win
NODE_VERSION=22.24.0
REPO=Mars-CRM-Agent/OpenSkydive

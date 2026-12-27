# Terraform merges *_override.tf over the other files in this folder.
# This one sends every call to Floci. The keys are dummies, so Terraform
# cannot touch a real AWS account while this file is present.
terraform {
  backend "s3" {
    bucket                      = "s3-bucket-2-govind-kemla1"
    key                         = "k8/terraform.tfstate"
    region                      = "ap-south-1"
    access_key                  = "test"
    secret_key                  = "test"
    use_path_style              = true
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_requesting_account_id  = true
    skip_region_validation      = true
    endpoints = {
      s3 = "http://localhost:4566"
    }
  }
}

provider "aws" {
  region                      = "ap-south-1"
  access_key                  = "test"
  secret_key                  = "test"
  s3_use_path_style           = true
  skip_credentials_validation = true
  skip_metadata_api_check     = true

  endpoints {
    autoscaling = "http://localhost:4566"
    ec2         = "http://localhost:4566"
    ecr         = "http://localhost:4566"
    eks         = "http://localhost:4566"
    iam         = "http://localhost:4566"
    s3          = "http://localhost:4566"
    s3control   = "http://localhost:4566"
    sts         = "http://localhost:4566"
  }
}

# Same Kubernetes version as the kubectl that Ansible installs.
resource "aws_eks_cluster" "eks" {
  version = "1.36"
}

# m5.xlarge = 4 vCPU, 16 GB, 58 pods. c7i-flex.large stops at 29 pods, which is
# too few for the shop + Argo CD + Prometheus + Velero. Nothing is billed.
resource "aws_eks_node_group" "node-grp" {
  instance_types = ["m5.xlarge"]
}

# Floci's OIDC issuer has an AWS-shaped name that is not served on the internet,
# so the thumbprint cannot be downloaded. Floci does not check it.
data "tls_certificate" "oidc_thumbprint" {
  count = 0
}

resource "aws_iam_openid_connect_provider" "eks_oidc" {
  thumbprint_list = ["0000000000000000000000000000000000000000"]
}

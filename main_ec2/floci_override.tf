# Terraform merges *_override.tf over the other files in this folder.
# This one sends every call to Floci. The keys are dummies, so Terraform
# cannot touch a real AWS account while this file is present.
terraform {
  backend "s3" {
    bucket                      = "s3-bucket-1-govind-kemla1"
    key                         = "ec2/terraform.tfstate"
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

# No Jenkins/jumphost EC2 any more: your Ubuntu machine does that job.
# The VPC, subnets, security group and IAM resources are still created.
resource "aws_instance" "ec2" {
  count = 0
}

output "jumphost_public_ip" {
  value = "not used - run everything on this Ubuntu machine"
}

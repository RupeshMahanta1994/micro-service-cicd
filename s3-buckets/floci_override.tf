# Terraform merges *_override.tf over the other files in this folder.
# This one sends every call to Floci. The keys are dummies, so Terraform
# cannot touch a real AWS account while this file is present.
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

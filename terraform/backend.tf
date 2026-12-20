terraform {
  backend "s3" {
    bucket       = "aws-devops-cicd-tfstate-802892343836"
    key          = "dev/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true
  }
}
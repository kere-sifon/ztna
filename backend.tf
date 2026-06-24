terraform {
  backend "s3" {
    bucket       = "kere-ztna-lab-tfstate"
    key          = "ztna-lab/terraform.tfstate"
    region       = "ca-central-1"
    encrypt      = true
    use_lockfile = true
  }
}

module "resource_group" {
  source = "./modules/resource_group"
  name = var.resource_group_name
  location = var.location
  tags = {
    environment = var.environment
    service = "profile-service"
  }
}

module "storage_account" {
  source = "./modules/storage_account"
  name = var.storage_account_name
  location = var.location
  resource_group_name = module.resource_group.name
  container_name = var.container_name
  tags = {
    environment = var.environment
    service = "profile-service"
  }
}

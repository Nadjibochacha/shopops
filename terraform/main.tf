data "aws_iam_role" "lab" {
  name = var.lab_role_name
}

resource "aws_ecr_repository" "service" {
  for_each = toset([
    "ui",
    "catalog",
    "cart",
    "orders",
    "checkout",
  ])

  name                 = each.key
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = {
    Name    = each.key
    Project = "ShopOps"
  }
}

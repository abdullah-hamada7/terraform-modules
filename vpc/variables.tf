# Define variables for network configuration to make the module reusable
variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  # No default value
}

variable "public_subnet_cidrs" {
  description = "List of CIDR blocks for the public subnets"
  type        = list(string)
  # No default value
}

variable "private_subnet_cidrs" {
  description = "List of CIDR blocks for the private subnets"
  type        = list(string)
  # No default value
}

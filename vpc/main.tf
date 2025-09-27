# 1. DYNAMICALLY GET AVAILABILITY ZONES
data "aws_availability_zones" "available" {
  state = "available"
}

# Use locals to create mappings that will drive the for_each loops.
locals {
  # Determine the number of AZs to use (the lesser of 3 or the actual number available)
  az_count = min(length(var.public_subnet_cidrs), length(data.aws_availability_zones.available.names))

  # Create a map of AZ names to CIDR blocks for easier iteration
  public_subnets = {
    for i in range(local.az_count) :
    data.aws_availability_zones.available.names[i] => var.public_subnet_cidrs[i]
  }
  private_subnets = {
    for i in range(local.az_count) :
    data.aws_availability_zones.available.names[i] => var.private_subnet_cidrs[i]
  }
}

# 2. CREATE CORE NETWORKING RESOURCES
resource "aws_vpc" "main" {
  cidr_block = var.vpc_cidr
  tags = {
    Name = "main-vpc"
  }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id
  tags = {
    Name = "main-igw"
  }
}

# 3. CREATE SUBNETS USING FOR_EACH (NO REPETITION)

/*

locals {
  public_subnets = {
    "us-east-1a" = "10.0.1.0/24",
    "us-east-1b" = "10.0.2.0/24",
    "us-east-1c" = "10.0.3.0/24",
  }
}


*/

resource "aws_subnet" "public" {
  for_each                = local.public_subnets
  vpc_id                  = aws_vpc.main.id
  cidr_block              = each.value # The CIDR block, e.g., "10.0.1.0/24"
  availability_zone       = each.key   # The AZ name, e.g., "us-east-1a"
  map_public_ip_on_launch = true       # Common for public subnets
  tags = {
    Name = "public-subnet-${each.key}"
  }
}

resource "aws_subnet" "private" {
  for_each          = local.private_subnets
  vpc_id            = aws_vpc.main.id
  cidr_block        = each.value
  availability_zone = each.key
  tags = {
    Name = "private-subnet-${each.key}"
  }
}

# 4. CREATE ELASTIC IPS AND NAT GATEWAYS IN EACH AZ FOR HIGH AVAILABILITY
resource "aws_eip" "nat_gw" {
  for_each   = aws_subnet.public
  domain     = "vpc"
  depends_on = [aws_internet_gateway.igw]
}

resource "aws_nat_gateway" "ngw" {
  for_each      = aws_subnet.public
  allocation_id = aws_eip.nat_gw[each.key].id
  subnet_id     = each.value.id
  tags = {
    Name = "nat-gw-${each.key}"
  }
}

# 5. CREATE ROUTE TABLES AND ROUTES
# A single route table for all public subnets
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }
  tags = { Name = "public-rt" }
}

# One private route table for each AZ, pointing to the NAT Gateway in that SAME AZ
resource "aws_route_table" "private" {
  for_each = local.private_subnets
  vpc_id   = aws_vpc.main.id
  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.ngw[each.key].id # Route to the local NAT GW
  }
  tags = { Name = "private-rt-${each.key}" }
}


# 6. ASSOCIATE ROUTE TABLES WITH SUBNETS
resource "aws_route_table_association" "public" {
  for_each       = aws_subnet.public
  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "private" {
  for_each  = aws_subnet.private
  subnet_id = each.value.id
  # Associate with the private route table from the same AZ
  route_table_id = aws_route_table.private[each.key].id
}
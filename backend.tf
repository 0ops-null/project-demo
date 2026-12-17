terraform {
  backend "consul" {
    address = "10.77.165.76:8500"
    scheme  = "http"
    path    = "terraform/vsphere/prod"
    lock    = true
  }
}

.PHONY: help bootstrap lxc pihole netbird vms k3s all

help:
	@echo "Available targets:"
	@echo "  bootstrap  - Phase 0: Bootstrap Proxmox host"
	@echo "  lxc        - Phase 1a: Create Pi-hole + NetBird LXC"
	@echo "  pihole     - Phase 1b: Setup Pi-hole"
	@echo "  netbird    - Phase 1c: Setup NetBird"
	@echo "  vms        - Phase 2a: Create k3s VMs"
	@echo "  k3s        - Phase 2b: Install k3s cluster"
	@echo "  all        - Run everything in order"

ANSIBLE = cd ansible && ansible-playbook

bootstrap:
	$(ANSIBLE) playbooks/00-bootstrap-proxmox.yml

lxc:
	$(ANSIBLE) playbooks/01-create-lxc.yml

pihole:
	$(ANSIBLE) playbooks/02-setup-pihole.yml

netbird:
	$(ANSIBLE) playbooks/03-setup-netbird.yml

vms:
	$(ANSIBLE) playbooks/04-create-k3s-vms.yml

k3s:
	$(ANSIBLE) playbooks/05-install-k3s.yml

all: bootstrap lxc pihole netbird vms k3s

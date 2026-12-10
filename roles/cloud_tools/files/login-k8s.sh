#!/bin/bash

#   ***********************************
#   Kubernetes Cluster Manager
#   begin     : Tue 08 Dec 2026
#   copyright : (c) 2026 Václav Dvorský
#   email     : hufhendr@gmail.com
#   $Id: k8s-login.sh, v1.0 08/12/2026
#   ***********************************

#   --------------------------------------------------------------------
#   This program is free software; you can redistribute it and/or modify
#   it under the terms of the GNU General Public Licence as published by
#   the Free Software Foundation; either version 2 of the Licence, or
#   (at your option) any later version.
#   --------------------------------------------------------------------

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
NC='\033[0m' # No Color

CHECKMARK="${GREEN}✓${NC}"
CROSSMARK="${RED}✗${NC}"
WARNING="${YELLOW}⚠${NC}"
INFO="${BLUE}ℹ${NC}"

# Logging functions
log_info() {
    echo -e "${INFO} ${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${CHECKMARK} ${GREEN}[SUCCESS]${NC} $1"
}

log_warn() {
    echo -e "${WARNING} ${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${CROSSMARK} ${RED}[ERROR]${NC} $1"
}

print_info() {
    local label=$1
    local value=$2
    local indent=${3:-4}
    printf "%${indent}s${BLUE}%-12s${NC} %s\n" "" "${label}:" "$value"
}

print_success() {
    local label=$1
    local value=$2
    local indent=${3:-4}
    printf "%${indent}s${GREEN}%-12s${NC} %s\n" "" "${label}:" "$value"
}

# Validate configuration
validate_config() {
    local missing_vars=()

    if [ -z "${K8S_CLUSTER_NAME}" ]; then
        missing_vars+=("K8S_CLUSTER_NAME")
    fi

    if [ -z "${K8S_CLUSTER_CONFIG}" ]; then
        missing_vars+=("K8S_CLUSTER_CONFIG")
    fi

    if [ -z "${KUBECONFIG}" ]; then
        missing_vars+=("KUBECONFIG")
    fi

    if [ ${#missing_vars[@]} -gt 0 ]; then
        log_error "Missing required environment variables!"
        log_error "Set these in your ~/.bash_aliases_ocp or ~/.bashrc:"
        log_error "  export KUBECONFIG='~/.kube/mgmt-lab.config'"
        log_error "  export K8S_CLUSTER_NAME='mgmt-lab'"
        log_error "  export K8S_CLUSTER_CONFIG='mgmt-lab.config'"
        return 1
    fi

    if [ ! -f "${KUBECONFIG}" ]; then
        log_error "Kubeconfig not found: ${KUBECONFIG}"
        log_error "Run Ansible playbook to deploy kubeconfigs."
        return 1
    fi

    return 0
}

# Show cluster info
show_cluster_info() {
    echo
    print_info "Cluster" "${K8S_CLUSTER_NAME}"
    print_info "Config" "${K8S_CLUSTER_CONFIG}"
    if [ -n "${K8S_CLUSTER_REGION}" ]; then
        print_info "Region" "${K8S_CLUSTER_REGION}"
    fi
    if [ -n "${K8S_CLUSTER_ENVIRONMENT}" ]; then
        print_info "Environment" "${K8S_CLUSTER_ENVIRONMENT}"
    fi
    echo
}

# Test cluster connection (triggers OIDC auth if needed)
test_connection() {
    log_info "Testing cluster connection..."
    if kubectl cluster-info 2>&1; then
        log_success "Cluster is accessible"
        return 0
    else
        log_error "Cannot connect to cluster"
        return 1
    fi
}

# Show current user (after auth)
show_identity() {
    if kubectl auth whoami &> /dev/null; then
        local user
        user=$(kubectl auth whoami -o jsonpath='{.status.userInfo.username}' 2>/dev/null)
        if [ -n "${user}" ]; then
            log_success "Authenticated as: ${user}"
        fi
    fi
}

# Status check only
status_check() {
    echo -e "${INFO} Checking Kubernetes cluster status..."
    echo

    if ! validate_config; then
        exit 1
    fi

    log_info "KUBECONFIG=${KUBECONFIG}"

    if kubectl cluster-info &> /dev/null; then
        echo -e "${CHECKMARK} Cluster connected"
        echo
        print_success "Cluster" "${K8S_CLUSTER_NAME}"
        print_success "Config" "${K8S_CLUSTER_CONFIG}"

        if kubectl auth whoami &> /dev/null; then
            local user
            user=$(kubectl auth whoami -o jsonpath='{.status.userInfo.username}' 2>/dev/null)
            print_success "User" "${user}"
        fi

        if kubectl get nodes &> /dev/null; then
            local node_count
            node_count=$(kubectl get nodes --no-headers 2>/dev/null | wc -l)
            print_success "Nodes" "${node_count}"
        fi

        exit 0
    else
        echo -e "${CROSSMARK} ${RED}[ERROR]${NC} Not connected to Kubernetes cluster"
        exit 1
    fi
}

# Clear OIDC token cache (force re-authentication)
clear_token_cache() {
    local cache_dir="${HOME}/.kube/cache/oidc-login"
    if [ -d "${cache_dir}" ]; then
        log_warn "Clearing OIDC token cache: ${cache_dir}"
        rm -rf "${cache_dir}"
        log_success "Token cache cleared"
    else
        log_info "No token cache to clear"
    fi
}

# Show help
show_help() {
    echo -e "${CYAN}┌──────────────────────────────────────────────────┐${NC}"
    echo -e "${CYAN}│            Kubernetes Cluster Manager            │${NC}"
    echo -e "${CYAN}└──────────────────────────────────────────────────┘${NC}"
    echo
    echo "Script for Kubernetes cluster access via OIDC"
    echo
    echo -e "${BLUE}Usage:${NC} $0 [OPTION]"
    echo
    echo -e "${YELLOW}Options:${NC}"
    echo "  -q, --quick      Quick connect (skip interactive confirmation)"
    echo "  -s, --status     Check current cluster status only"
    echo "  -f, --force      Clear OIDC token cache and force re-authentication"
    echo "  -h, --help       Show this help message"
    echo
    echo -e "${GREEN}Environment variables:${NC}"
    echo "  KUBECONFIG               Path to kubeconfig (REQUIRED, set by alias)"
    echo "  K8S_CLUSTER_NAME         Cluster name (REQUIRED, e.g. mgmt-lab)"
    echo "  K8S_CLUSTER_CONFIG       Kubeconfig filename (REQUIRED, e.g. mgmt-lab.config)"
    echo "  K8S_CLUSTER_REGION       Region (optional, display only)"
    echo "  K8S_CLUSTER_ENVIRONMENT  Environment (optional, display only)"
    echo
    echo -e "${CYAN}Examples:${NC}"
    echo "  $0               # Interactive connect"
    echo "  $0 --quick       # Quick connect"
    echo "  $0 --status      # Check status"
    echo "  $0 --force       # Force re-authentication"
    echo
    echo -e "${MAGENTA}Aliases in .bash_aliases_ocp:${NC}"
    echo "  ocl-mgmt-lab          # Connect to mgmt-lab"
    echo "  ocl-mgmt-lab-status   # Check status"
}

# Main script
main() {
    # Check for help flag
    if [ "$1" = "--help" ] || [ "$1" = "-h" ]; then
        show_help
        exit 0
    fi

    # Check for status flag
    if [ "$1" = "--status" ] || [ "$1" = "-s" ]; then
        status_check
    fi

    # Check for force flag
    if [ "$1" = "--force" ] || [ "$1" = "-f" ]; then
        clear_token_cache
        # Continue to normal connect
    fi

    # Check for quick flag
    QUICK_MODE=false
    if [ "$1" = "--quick" ] || [ "$1" = "-q" ]; then
        QUICK_MODE=true
    fi

    # Validate config
    if ! validate_config; then
        exit 1
    fi

    # Show header
    echo -e "${CYAN}┌──────────────────────────────────────────────────┐${NC}"
    echo -e "${CYAN}│            Kubernetes Cluster Manager            │${NC}"
    echo -e "${CYAN}└──────────────────────────────────────────────────┘${NC}"

    # Show cluster info
    show_cluster_info

    # Show KUBECONFIG
    log_info "KUBECONFIG=${KUBECONFIG}"

    # Interactive confirmation (unless quick mode)
    if [ "${QUICK_MODE}" = false ]; then
        read -p "Connect to ${K8S_CLUSTER_NAME}? (Y/n): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]] && [[ -n $REPLY ]]; then
            log_info "Connection cancelled."
            exit 0
        fi
    fi

    # Test connection (triggers OIDC auth)
    if test_connection; then
        show_identity
        log_success "Ready to use kubectl/oc commands"
        return 0
    else
        log_error "Connection failed"
        return 1
    fi
}

# Run main function
main "$@"

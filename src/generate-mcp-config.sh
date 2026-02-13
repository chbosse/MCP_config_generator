#!/bin/bash
# MCP Configuration Generator for Claude Code
# Generates .mcp.json and .env files from mcp.json
# Version: 2.0.0

set -e

# ============================================================
# GLOBAL VARIABLES
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INPUT_FILE="${INPUT_FILE:-./mcp.json}"
OUTPUT_DIR="${OUTPUT_DIR:-.}"
ONLY_TYPE=""
SERVERS_LIST=""
INCLUDE_DISABLED=false
DRY_RUN=false
VERBOSE=false
SKIP_REMOTE_CHECK=false
GLOBAL_MODE=false
AUTO_INSTALL=false
VALIDATE_CONFIG=false
SKIP_VALIDATION=false

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# ============================================================
# HELPER FUNCTIONS
# ============================================================

log_info() {
    echo -e "${BLUE}ℹ${NC} $1"
}

log_success() {
    echo -e "${GREEN}✓${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}⚠${NC} $1"
}

log_error() {
    echo -e "${RED}✗${NC} $1" >&2
}

log_verbose() {
    if [ "$VERBOSE" = true ]; then
        echo -e "${BLUE}[VERBOSE]${NC} $1"
    fi
}

# ============================================================
# USAGE / HELP
# ============================================================

show_help() {
    cat << EOF
MCP Configuration Generator for Claude Code

Generate .mcp.json and .env files from mcp.json for use with Claude Code

USAGE:
    ./generate-mcp-config.sh [OPTIONS]

OPTIONS:
    --input PATH          Path to mcp.json (default: ./mcp.json)
    --output DIR          Output directory (default: . [current directory])
    --servers LIST        Comma-separated server names to process
    --include-disabled    Include disabled servers (default: skip)
    --dry-run            Show what would be generated without creating files
    --verbose            Show detailed output
    --skip-remote-check  Skip checking for remote MCP server versions
    --auto-install       Automatically install missing MCP servers (e.g., Slack)
    --validate           Validate configuration after generation (check dependencies, SSL, etc.)
    --skip-validation    Skip all validation checks
    --global             Use global mode (search multiple paths)
    --help               Show this help message

EXAMPLES:
    # Generate .mcp.json and .env from default mcp.json
    ./generate-mcp-config.sh

    # Generate for specific servers only
    ./generate-mcp-config.sh --servers slack,github

    # Auto-install Slack MCP if not present
    ./generate-mcp-config.sh --auto-install

    # Dry run to preview what would be generated
    ./generate-mcp-config.sh --dry-run --verbose

    # Include disabled servers
    ./generate-mcp-config.sh --include-disabled

WORKFLOW:
    1. Run: ./generate-mcp-config.sh
    2. Edit .env file and add your credentials
       (On macOS: Open TextEdit, press Cmd+O, then Cmd+Shift+G to find hidden files)
    3. Run Claude Code and type /mcp to see configured servers

EOF
}

# ============================================================
# ARGUMENT PARSING
# ============================================================

parse_args() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            --input)
                INPUT_FILE="$2"
                shift 2
                ;;
            --output)
                OUTPUT_DIR="$2"
                shift 2
                ;;
            --servers)
                SERVERS_LIST="$2"
                shift 2
                ;;
            --include-disabled)
                INCLUDE_DISABLED=true
                shift
                ;;
            --dry-run)
                DRY_RUN=true
                shift
                ;;
            --verbose)
                VERBOSE=true
                shift
                ;;
            --skip-remote-check)
                SKIP_REMOTE_CHECK=true
                shift
                ;;
            --auto-install)
                AUTO_INSTALL=true
                shift
                ;;
            --validate)
                VALIDATE_CONFIG=true
                shift
                ;;
            --skip-validation)
                SKIP_VALIDATION=true
                shift
                ;;
            --global)
                GLOBAL_MODE=true
                shift
                ;;
            --help|-h)
                show_help
                exit 0
                ;;
            *)
                log_error "Unknown option: $1"
                show_help
                exit 1
                ;;
        esac
    done
}

# ============================================================
# VALIDATION FUNCTIONS
# ============================================================

validate_json() {
    local json_file="$1"

    log_verbose "Validating JSON file: $json_file"

    if [ ! -f "$json_file" ]; then
        log_error "File not found: $json_file"
        return 1
    fi

    if [ ! -r "$json_file" ]; then
        log_error "File not readable: $json_file"
        return 1
    fi

    # Try jq first
    if command -v jq &> /dev/null; then
        if ! jq empty "$json_file" 2>/dev/null; then
            log_error "Invalid JSON format in $json_file"
            return 1
        fi
    else
        # Fallback to Python
        if ! python3 -m json.tool "$json_file" > /dev/null 2>&1; then
            log_error "Invalid JSON format in $json_file"
            return 1
        fi
    fi

    log_verbose "JSON validation successful"
    return 0
}

detect_mode() {
    if [ "$GLOBAL_MODE" = true ]; then
        log_verbose "Global mode enabled"

        # Search for mcp.json in multiple locations
        local search_paths=(
            "$INPUT_FILE"
            "$HOME/.config/mcp/mcp.json"
            "$HOME/mcp.json"
            "$(pwd)/mcp.json"
        )

        for path in "${search_paths[@]}"; do
            if [ -f "$path" ]; then
                INPUT_FILE="$path"
                log_info "Found mcp.json at: $INPUT_FILE"
                OUTPUT_DIR="${OUTPUT_DIR:-$(dirname "$INPUT_FILE")}"
                return 0
            fi
        done

        log_error "Could not find mcp.json in any search path"
        return 1
    else
        log_verbose "Local mode (default)"
        OUTPUT_DIR="${OUTPUT_DIR:-.}"
    fi

    return 0
}

# ============================================================
# REMOTE CHECK FUNCTION
# ============================================================

check_remote_mcp() {
    local server_name="$1"
    local remote_url=""

    if [ "$SKIP_REMOTE_CHECK" = true ]; then
        log_verbose "Skipping remote check for $server_name (--skip-remote-check)"
        return 1
    fi

    # Map server names to remote URLs
    case "$server_name" in
        slack)
            # Try main branch (stable)
            remote_url="https://raw.githubusercontent.com/IDme/mcp-servers/main/slack-integration/scripts/install-for-users.sh"
            ;;
        # Add more servers as they become available
        # github)
        #     remote_url="https://..."
        #     ;;
    esac

    if [ -n "$remote_url" ]; then
        log_verbose "Checking for remote version of $server_name at $remote_url"

        if curl -sSLf --max-time 5 "$remote_url" > /dev/null 2>&1; then
            log_success "Remote version available for $server_name"
            log_verbose "  URL: $remote_url"
            echo "$remote_url"
            return 0
        else
            log_warning "Remote check failed for $server_name, using local configuration"
            return 1
        fi
    fi

    log_verbose "No remote mapping for $server_name"
    return 1
}

# ============================================================
# INSTALLATION FUNCTIONS
# ============================================================

install_slack_mcp() {
    local server_name="$1"

    if [ "$server_name" != "slack" ]; then
        log_verbose "Installation only supported for Slack MCP server"
        return 1
    fi

    log_info "Installing Slack MCP server..."

    local install_dir="$HOME/mcp-servers"
    local repo_url="https://github.com/IDme/mcp-servers.git"

    # Check if already cloned
    if [ -d "$install_dir/.git" ]; then
        log_info "Repository already exists, updating..."
        cd "$install_dir"
        git fetch origin

        # Try to checkout TES-2542 branch first, fallback to main
        if git checkout TES-2542 2>/dev/null; then
            log_verbose "Checked out TES-2542 branch"
            git pull origin TES-2542
        elif git checkout main 2>/dev/null; then
            log_verbose "Checked out main branch"
            git pull origin main
        else
            log_error "Failed to checkout any branch"
            return 1
        fi
    else
        # Clone the repository
        log_info "Cloning repository (requires Git authentication)..."
        mkdir -p "$HOME/mcp-servers"
        cd "$HOME/mcp-servers"

        # Try TES-2542 branch first
        if git clone --branch TES-2542 "$repo_url" . 2>/dev/null; then
            log_success "Cloned TES-2542 branch"
        elif git clone --branch main "$repo_url" . 2>/dev/null; then
            log_success "Cloned main branch"
        elif git clone "$repo_url" . 2>/dev/null; then
            log_success "Cloned repository (default branch)"
        else
            log_error "Failed to clone repository"
            log_error "Please ensure you have Git access to: $repo_url"
            log_error "You may need to authenticate with: gh auth login"
            return 1
        fi
    fi

    # Run installation from local copy
    local install_script="$install_dir/slack-integration/scripts/install-for-users.sh"
    if [ -f "$install_script" ]; then
        log_info "Running installation script..."
        bash "$install_script"
        log_success "Slack MCP server installed successfully"
        return 0
    else
        log_error "Installation script not found at: $install_script"
        return 1
    fi
}

check_and_install_server() {
    local json_file="$1"
    local server_name="$2"

    # Only check for Slack server
    if [ "$server_name" != "slack" ]; then
        return 0
    fi

    # Get the cwd path from config
    local cwd_path=$(get_server_field "$json_file" "$server_name" "cwd" "")

    if [ -z "$cwd_path" ]; then
        log_verbose "No cwd specified for $server_name, skipping installation check"
        return 0
    fi

    # Expand ~ to user's home directory
    cwd_path="${cwd_path/#\~/$HOME}"

    log_verbose "Checking if directory exists: $cwd_path"

    # Check if directory exists
    if [ ! -d "$cwd_path" ]; then
        log_warning "Slack MCP server directory not found: $cwd_path"

        if [ "$AUTO_INSTALL" = true ]; then
            log_info "Auto-install enabled, installing Slack MCP server..."
            install_slack_mcp "$server_name"
            return $?
        else
            log_info "To install, run with --auto-install flag or execute:"
            echo "  curl -sSL https://raw.githubusercontent.com/IDme/mcp-servers/main/slack-integration/scripts/install-for-users.sh | bash"
            echo ""
            read -p "Would you like to install it now? (y/N): " -n 1 -r
            echo ""
            if [[ $REPLY =~ ^[Yy]$ ]]; then
                install_slack_mcp "$server_name"
                return $?
            else
                log_warning "Skipping Slack MCP server installation"
                return 1
            fi
        fi
    else
        log_verbose "Slack MCP server directory exists: $cwd_path"
        return 0
    fi
}

# ============================================================
# JSON PARSING FUNCTIONS
# ============================================================

get_server_names() {
    local json_file="$1"

    if command -v jq &> /dev/null; then
        jq -r '.mcpServers | keys[]' "$json_file" 2>/dev/null
    else
        python3 << EOF
import json, sys
try:
    with open("$json_file") as f:
        data = json.load(f)
        if "mcpServers" in data:
            for name in data["mcpServers"].keys():
                print(name)
except Exception as e:
    sys.exit(1)
EOF
    fi
}

get_server_config() {
    local json_file="$1"
    local server_name="$2"

    if command -v jq &> /dev/null; then
        jq -r ".mcpServers[\"$server_name\"]" "$json_file" 2>/dev/null
    else
        python3 << EOF
import json, sys
try:
    with open("$json_file") as f:
        data = json.load(f)
        if "mcpServers" in data and "$server_name" in data["mcpServers"]:
            print(json.dumps(data["mcpServers"]["$server_name"], indent=2))
except Exception as e:
    sys.exit(1)
EOF
    fi
}

get_server_field() {
    local json_file="$1"
    local server_name="$2"
    local field_name="$3"
    local default_value="${4:-}"

    if command -v jq &> /dev/null; then
        jq -r ".mcpServers[\"$server_name\"][\"$field_name\"] // \"$default_value\"" "$json_file" 2>/dev/null
    else
        python3 << EOF
import json, sys
try:
    with open("$json_file") as f:
        data = json.load(f)
        value = data.get("mcpServers", {}).get("$server_name", {}).get("$field_name", "$default_value")
        print(value if value else "$default_value")
except Exception as e:
    print("$default_value")
EOF
    fi
}

is_server_disabled() {
    local json_file="$1"
    local server_name="$2"

    local disabled=$(get_server_field "$json_file" "$server_name" "_disabled" "false")

    if [ "$disabled" = "true" ]; then
        return 0  # Is disabled
    else
        return 1  # Not disabled
    fi
}

# ============================================================
# GENERATION FUNCTIONS
# ============================================================

append_to_env_file() {
    local json_file="$1"
    local server_name="$2"
    local output_file="$3"

    log_verbose "Adding $server_name to combined .env file"

    # Extract metadata
    local description=$(get_server_field "$json_file" "$server_name" "_description" "No description")
    local type=$(get_server_field "$json_file" "$server_name" "_type" "unknown")
    local auth=$(get_server_field "$json_file" "$server_name" "_auth" "See documentation")
    local setup_url=$(get_server_field "$json_file" "$server_name" "_setup_url" "")
    local docs=$(get_server_field "$json_file" "$server_name" "_docs" "")

    # Add section header
    cat >> "$output_file" << EOF
# ============================================================
# ${server_name} MCP Server
# ============================================================
# Description: ${description}
# Type: ${type}
# Auth: ${auth}
EOF

    [ -n "$setup_url" ] && echo "# Setup: ${setup_url}" >> "$output_file"
    [ -n "$docs" ] && echo "# Docs: ${docs}" >> "$output_file"
    echo "" >> "$output_file"

    # Extract environment variables from env object
    local env_vars=""
    if command -v jq &> /dev/null; then
        env_vars=$(jq -r ".mcpServers[\"$server_name\"].env // {} | keys[]" "$json_file" 2>/dev/null)
    else
        env_vars=$(python3 << EOF
import json
try:
    with open("$json_file") as f:
        data = json.load(f)
        env = data.get("mcpServers", {}).get("$server_name", {}).get("env", {})
        for key in env.keys():
            print(key)
except:
    pass
EOF
)
    fi

    if [ -n "$env_vars" ]; then
        while IFS= read -r var_name; do
            echo "# ${var_name} (for ${server_name})" >> "$output_file"
            echo "${var_name}=YOUR_VALUE_HERE" >> "$output_file"
        done <<< "$env_vars"
    else
        echo "# No environment variables required" >> "$output_file"
    fi

    # Add OAuth scopes if present
    local scopes=""
    if command -v jq &> /dev/null; then
        scopes=$(jq -r ".mcpServers[\"$server_name\"]._required_scopes[]? // empty" "$json_file" 2>/dev/null)
    fi

    if [ -n "$scopes" ]; then
        echo "# Required OAuth Scopes:" >> "$output_file"
        while IFS= read -r scope; do
            echo "#   - ${scope}" >> "$output_file"
        done <<< "$scopes"
    fi

    echo "" >> "$output_file"
    log_verbose "Added $server_name to .env file"
}

append_to_mcp_config() {
    local json_file="$1"
    local server_name="$2"
    local temp_file="$3"

    log_verbose "Adding $server_name to .mcp.json"

    # Get server config without metadata fields
    local server_config=$(get_server_config "$json_file" "$server_name")

    # Remove metadata fields (those starting with _) and expand ~ in cwd paths
    if command -v jq &> /dev/null; then
        # First remove metadata fields, then expand ~ in cwd
        server_config=$(echo "$server_config" | jq --arg home "$HOME" -c '
            with_entries(select(.key | startswith("_") | not)) |
            if .cwd then .cwd |= gsub("^~"; $home) else . end
        ')
        # Append to temp file (we'll combine later)
        echo "${server_name}|||${server_config}" >> "$temp_file"
    else
        # Python fallback
        python3 << EOF >> "$temp_file"
import json
import os
with open("$json_file") as f:
    data = json.load(f)
    server_config = data.get("mcpServers", {}).get("$server_name", {})
    # Remove metadata fields
    clean_config = {k: v for k, v in server_config.items() if not k.startswith("_")}
    # Expand ~ in cwd field
    if "cwd" in clean_config and clean_config["cwd"].startswith("~"):
        clean_config["cwd"] = clean_config["cwd"].replace("~", os.path.expanduser("~"), 1)
    print("$server_name|||" + json.dumps(clean_config, separators=(',', ':')))
EOF
    fi

    log_verbose "Added $server_name to config"
}

# ============================================================
# VALIDATION FUNCTIONS
# ============================================================

check_dependencies() {
    local server_name="$1"
    local server_type="$2"
    local issues=0

    log_verbose "Checking dependencies for $server_name ($server_type)"

    case "$server_type" in
        "local-python")
            if ! command -v python3 &> /dev/null; then
                log_error "Python 3 not found (required for $server_name)"
                echo "  Install: brew install python3 (macOS) or apt install python3 (Linux)"
                ((issues++))
            fi
            if ! command -v uv &> /dev/null; then
                log_warning "uv not found (recommended for $server_name)"
                echo "  Install: curl -LsSf https://astral.sh/uv/install.sh | sh"
                ((issues++))
            fi
            ;;
        "local-node"|"typescript")
            if ! command -v node &> /dev/null; then
                log_error "Node.js not found (required for $server_name)"
                echo "  Install: brew install node (macOS) or apt install nodejs (Linux)"
                ((issues++))
            fi
            if ! command -v npm &> /dev/null; then
                log_warning "npm not found (recommended for $server_name)"
                ((issues++))
            fi
            ;;
        "docker")
            if ! command -v docker &> /dev/null; then
                log_error "Docker not found (required for $server_name)"
                echo "  Install: https://docs.docker.com/get-docker/"
                ((issues++))
            fi
            ;;
    esac

    return $issues
}

check_ssl_certificates() {
    local server_name="$1"
    local url="$2"

    log_verbose "Checking SSL certificates for $server_name"

    # Skip if not HTTPS
    if [[ ! "$url" =~ ^https:// ]]; then
        return 0
    fi

    # Extract domain from URL
    local domain=$(echo "$url" | sed -E 's|https?://([^/]+).*|\1|')

    log_verbose "Testing SSL connection to $domain"

    # Test SSL connection
    if command -v curl &> /dev/null; then
        if ! curl -sSf --max-time 5 "$url" > /dev/null 2>&1; then
            local error_msg=$(curl -sS --max-time 5 "$url" 2>&1)

            # Check for authentication errors first
            if echo "$error_msg" | grep -q "401\|403\|Unauthorized\|Forbidden"; then
                log_error "Authentication error for $server_name"
                echo ""
                echo "  Authentication failed or expired"
                echo ""

                # Offer to reset authentication for Google MCP
                if [[ "$server_name" == "google-mcp" ]]; then
                    # Find reset script
                    local reset_script=""
                    for path in \
                        "$SCRIPT_DIR/src/reset-google-mcp-auth.sh" \
                        "$SCRIPT_DIR/reset-google-mcp-auth.sh" \
                        "$(dirname "$0")/reset-google-mcp-auth" \
                        "$HOME/.local/bin/reset-google-mcp-auth"; do
                        if [ -f "$path" ]; then
                            reset_script="$path"
                            break
                        fi
                    done

                    if [ -n "$reset_script" ]; then
                        read -p "  Would you like to reset authentication? (y/N): " -n 1 -r
                        echo ""
                        if [[ $REPLY =~ ^[Yy]$ ]]; then
                            echo ""
                            bash "$reset_script"
                            return 1
                        fi
                    else
                        echo "  Run: ./src/reset-google-mcp-auth.sh"
                    fi
                fi
                echo ""
                return 1
            elif echo "$error_msg" | grep -q "SSL certificate problem\|SELF_SIGNED_CERT_IN_CHAIN"; then
                log_error "SSL certificate error for $server_name"
                echo ""
                echo "  Possible causes:"
                echo "  1. Corporate SSL inspection proxy (Cloudflare Gateway)"
                echo "  2. Self-signed certificate"
                echo "  3. Certificate not in system trust store"
                echo ""
                # Offer automated fix for specific servers
                if [[ "$server_name" == "atlassian" ]]; then
                    echo ""
                    echo "  Cause: Cloudflare Gateway or corporate SSL inspection proxy"
                    echo ""

                    # Find fix script (check multiple locations)
                    local fix_script=""
                    for path in \
                        "$SCRIPT_DIR/src/fix-atlassian-ssl.sh" \
                        "$SCRIPT_DIR/fix-atlassian-ssl.sh" \
                        "$(dirname "$0")/fix-atlassian-ssl" \
                        "$HOME/.local/bin/fix-atlassian-ssl"; do
                        if [ -f "$path" ]; then
                            fix_script="$path"
                            break
                        fi
                    done

                    if [ -n "$fix_script" ]; then
                        read -p "  Would you like to run the automated SSL fix? (y/N): " -n 1 -r
                        echo ""
                        if [[ $REPLY =~ ^[Yy]$ ]]; then
                            echo ""
                            bash "$fix_script"
                            echo ""
                            log_info "SSL fix completed. Re-validating..."
                            # Re-test connection
                            if curl -sSf --max-time 5 "$url" > /dev/null 2>&1; then
                                log_success "SSL connection now works!"
                                return 0
                            else
                                log_warning "Still having issues. You may need to restart Claude Code."
                            fi
                        fi
                    else
                        echo "  Run: ./src/fix-atlassian-ssl.sh"
                    fi
                elif [[ "$server_name" == "google-mcp" ]]; then
                    echo ""
                    echo "  Cause: Missing system certificates or VPN connection"
                    echo ""

                    # Find fix script
                    local fix_script=""
                    for path in \
                        "$SCRIPT_DIR/src/fix-google-mcp-ssl.sh" \
                        "$SCRIPT_DIR/fix-google-mcp-ssl.sh" \
                        "$(dirname "$0")/fix-google-mcp-ssl" \
                        "$HOME/.local/bin/fix-google-mcp-ssl"; do
                        if [ -f "$path" ]; then
                            fix_script="$path"
                            break
                        fi
                    done

                    if [ -n "$fix_script" ]; then
                        read -p "  Would you like to run the automated SSL fix? (y/N): " -n 1 -r
                        echo ""
                        if [[ $REPLY =~ ^[Yy]$ ]]; then
                            echo ""
                            bash "$fix_script"
                            echo ""
                            log_info "SSL fix completed. Re-validating..."
                            # Re-test connection
                            if curl -sSf --max-time 5 "$url" > /dev/null 2>&1; then
                                log_success "SSL connection now works!"
                                return 0
                            else
                                log_warning "Still having issues. Ensure you're on ID.me VPN."
                            fi
                        fi
                    else
                        echo "  Run: ./src/fix-google-mcp-ssl.sh"
                    fi
                else
                    echo "  Solutions:"
                    echo "  • Add certificate to system trust store"
                    echo "  • Set NODE_EXTRA_CA_CERTS environment variable"
                fi
                echo ""
                return 1
            else
                log_warning "Connection test failed for $server_name (might be expected)"
                log_verbose "Error: $error_msg"
            fi
        else
            log_success "SSL connection test passed for $server_name"
        fi
    fi

    return 0
}

check_port_availability() {
    local port="$1"

    if [ -z "$port" ]; then
        return 0
    fi

    log_verbose "Checking if port $port is available"

    if command -v lsof &> /dev/null; then
        if lsof -Pi :$port -sTCP:LISTEN -t >/dev/null 2>&1; then
            log_warning "Port $port is already in use"
            echo "  Check what's using it: lsof -i :$port"
            echo "  Kill process: kill \$(lsof -t -i:$port)"
            return 1
        fi
    elif command -v netstat &> /dev/null; then
        if netstat -an | grep -q ":$port.*LISTEN"; then
            log_warning "Port $port is already in use"
            return 1
        fi
    fi

    return 0
}

validate_server_config() {
    local json_file="$1"
    local server_name="$2"

    if [ "$SKIP_VALIDATION" = true ]; then
        log_verbose "Skipping validation for $server_name (--skip-validation)"
        return 0
    fi

    log_verbose "Validating configuration for $server_name"

    local server_type=$(get_server_field "$json_file" "$server_name" "_type" "unknown")
    local issues=0

    # Check dependencies based on server type
    check_dependencies "$server_name" "$server_type" || ((issues+=$?))

    # For HTTP servers, check SSL certificates
    local url=$(get_server_field "$json_file" "$server_name" "url" "")
    if [ -n "$url" ]; then
        check_ssl_certificates "$server_name" "$url" || ((issues++))
    fi

    # Check if cwd directory exists for local servers
    local cwd_path=$(get_server_field "$json_file" "$server_name" "cwd" "")
    if [ -n "$cwd_path" ]; then
        cwd_path="${cwd_path/#\~/$HOME}"
        if [ ! -d "$cwd_path" ]; then
            log_warning "Working directory not found for $server_name: $cwd_path"
            echo "  This server may not start until installed"
            ((issues++))
        fi
    fi

    # Check for missing environment variables
    local env_vars=""
    if command -v jq &> /dev/null; then
        env_vars=$(jq -r ".mcpServers[\"$server_name\"].env // {} | keys[]" "$json_file" 2>/dev/null)
    fi

    if [ -n "$env_vars" ]; then
        log_verbose "Required environment variables for $server_name:"
        while IFS= read -r var_name; do
            log_verbose "  - $var_name"
        done <<< "$env_vars"
    fi

    if [ $issues -gt 0 ]; then
        log_warning "$server_name has $issues potential issue(s)"
        return 1
    fi

    return 0
}

run_post_generation_validation() {
    local json_file="$1"
    shift
    local servers=("$@")

    if [ "$SKIP_VALIDATION" = true ]; then
        log_verbose "Skipping post-generation validation"
        return 0
    fi

    if [ "$VALIDATE_CONFIG" != true ]; then
        log_verbose "Post-generation validation not requested (use --validate to enable)"
        return 0
    fi

    echo ""
    log_info "Running post-generation validation..."
    echo ""

    local validation_issues=0

    for server_name in "${servers[@]}"; do
        validate_server_config "$json_file" "$server_name" || ((validation_issues++))
    done

    echo ""
    if [ $validation_issues -eq 0 ]; then
        log_success "All validations passed!"
    else
        log_warning "$validation_issues server(s) have potential issues"
        echo ""
        echo "To fix issues:"
        echo "  1. Review warnings above"
        echo "  2. Install missing dependencies"
        echo "  3. Configure SSL certificates if needed"
        echo "  4. Re-run: ./generate-mcp-config.sh --validate"
    fi
    echo ""

    return 0
}

# ============================================================
# MAIN GENERATION ORCHESTRATOR
# ============================================================

generate_configs() {
    local json_file="$1"

    # Detect mode and validate
    if ! detect_mode; then
        return 1
    fi

    # Validate JSON
    if ! validate_json "$json_file"; then
        log_error "JSON validation failed"
        return 1
    fi

    log_info "Generating MCP configurations for Claude Code..."
    log_info "Input: $json_file"
    log_info "Output: $OUTPUT_DIR"

    if [ "$DRY_RUN" = true ]; then
        log_warning "DRY RUN MODE - No files will be created"
    fi

    # Get list of servers to process
    local all_servers=$(get_server_names "$json_file")
    local servers_to_process=()

    if [ -n "$SERVERS_LIST" ]; then
        # Process only specified servers
        IFS=',' read -ra servers_to_process <<< "$SERVERS_LIST"
        log_verbose "Processing specified servers: ${servers_to_process[*]}"
    else
        # Process all servers (optionally excluding disabled)
        while IFS= read -r server_name; do
            if is_server_disabled "$json_file" "$server_name"; then
                if [ "$INCLUDE_DISABLED" = true ]; then
                    servers_to_process+=("$server_name")
                    log_verbose "Including disabled server: $server_name"
                else
                    log_verbose "Skipping disabled server: $server_name"
                fi
            else
                servers_to_process+=("$server_name")
            fi
        done <<< "$all_servers"
    fi

    if [ ${#servers_to_process[@]} -eq 0 ]; then
        log_warning "No servers to process"
        return 0
    fi

    log_info "Processing ${#servers_to_process[@]} server(s): ${servers_to_process[*]}"

    # Temp files for building combined configs
    local mcp_temp=$(mktemp)
    local env_file="$OUTPUT_DIR/.env"
    local mcp_file="$OUTPUT_DIR/.mcp.json"

    trap "rm -f $mcp_temp" EXIT

    if [ "$DRY_RUN" = false ]; then
        # Initialize .env file with header
        local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
        cat > "$env_file" << EOF
# ============================================================
# MCP Servers Environment Variables for Claude Code
# Generated: ${timestamp}
# Source: ${json_file}
# ============================================================
#
# SECURITY WARNING:
# - Never commit this file to version control!
# - Add to .gitignore: echo ".env" >> .gitignore
# - Set restrictive permissions: chmod 600 .env
# - Rotate tokens regularly
#
# USAGE:
# 1. Fill in YOUR_VALUE_HERE placeholders with actual credentials
# 2. Run Claude Code and type /mcp to see configured servers
# ============================================================

EOF
    fi

    # Generate configs for each server
    local success_count=0
    local failure_count=0

    for server_name in "${servers_to_process[@]}"; do
        log_info "Processing: $server_name"

        # Check if server needs installation (Slack MCP)
        if ! check_and_install_server "$json_file" "$server_name"; then
            log_warning "Server $server_name not installed, skipping configuration"
            ((failure_count++))
            continue
        fi

        local server_config=$(get_server_config "$json_file" "$server_name")
        if [ -z "$server_config" ] || [ "$server_config" = "null" ]; then
            log_error "Failed to get config for $server_name"
            ((failure_count++))
            continue
        fi

        if [ "$DRY_RUN" = false ]; then
            # Append to .env file
            append_to_env_file "$json_file" "$server_name" "$env_file"

            # Append to temp MCP config
            append_to_mcp_config "$json_file" "$server_name" "$mcp_temp"

            log_success "Processed $server_name"
        else
            log_info "Would process: $server_name"
        fi

        ((success_count++))
    done

    # Build final .mcp.json from temp file
    if [ "$DRY_RUN" = false ]; then
        log_info "Building .mcp.json..."

        if command -v jq &> /dev/null; then
            # Build JSON using jq - read temp file and construct JSON
            local combined_json=""
            local first=true

            while IFS= read -r line; do
                if [ -n "$line" ]; then
                    local name=$(echo "$line" | cut -d'|' -f1)
                    local config=$(echo "$line" | cut -d'|' -f4-)

                    if [ "$first" = true ]; then
                        combined_json="\"$name\": $config"
                        first=false
                    else
                        combined_json="$combined_json, \"$name\": $config"
                    fi
                fi
            done < "$mcp_temp"

            # Check if we have any servers to write
            if [ -z "$combined_json" ]; then
                # No servers processed - write empty but valid JSON
                echo '{"mcpServers": {}}' | jq '.' > "$mcp_file"
            else
                echo "{\"mcpServers\": {$combined_json}}" | jq '.' > "$mcp_file"
            fi
        else
            # Python fallback
            python3 << EOF > "$mcp_file"
import json
result = {}
with open("$mcp_temp") as f:
    for line in f:
        if '|||' in line:
            parts = line.strip().split('|||', 1)
            if len(parts) == 2:
                name, config = parts
                result[name] = json.loads(config)
print(json.dumps({"mcpServers": result}, indent=2))
EOF
        fi

        log_success "Generated .mcp.json"
    fi

    # Set restrictive permissions
    if [ "$DRY_RUN" = false ]; then
        chmod 600 "$env_file" 2>/dev/null || true
        log_verbose "Set restrictive permissions on .env file"
    fi

    # Generate simple README
    if [ "$DRY_RUN" = false ]; then
        cat > "$OUTPUT_DIR/README.md" << EOF
# MCP Configuration for Claude Code

Generated on: $(date '+%Y-%m-%d %H:%M:%S')
Source: $json_file

## Files Generated

- \`.mcp.json\` - MCP server configurations for Claude Code
- \`.env\` - Environment variables (credentials and tokens)
- \`README.md\` - This file

## Quick Start

### 1. Configure Credentials

Edit the \`.env\` file and replace \`YOUR_VALUE_HERE\` placeholders with your actual credentials:

\`\`\`bash
nano .env
\`\`\`

### 2. Use with Claude Code

Run Claude Code in this directory:

\`\`\`bash
claude
\`\`\`

Type \`/mcp\` to open the MCP settings panel and see all configured servers.

## Configured Servers

EOF
        for server_name in "${servers_to_process[@]}"; do
            local description=$(get_server_field "$json_file" "$server_name" "_description" "No description")
            echo "- **$server_name**: $description" >> "$OUTPUT_DIR/README.md"
        done

        cat >> "$OUTPUT_DIR/README.md" << 'EOF'

## Security Best Practices

⚠️  **IMPORTANT:** The `.env` file contains sensitive credentials!

1. **Never commit to version control**
   ```bash
   echo ".env" >> .gitignore
   echo ".mcp.json" >> .gitignore
   ```

2. **Set restrictive permissions**
   ```bash
   chmod 600 .env
   ```

3. **Rotate tokens regularly**
   - Set calendar reminders for token rotation
   - Use different tokens for different environments

4. **Use minimal OAuth scopes**
   - Only grant necessary permissions
   - Use read-only scopes when possible

## Troubleshooting

### Claude Code doesn't see the servers

1. Verify you're running Claude Code in the directory containing `.mcp.json`
2. Check that `.env` file has correct values (no `YOUR_VALUE_HERE` placeholders)
3. Type `/mcp` in Claude Code to open MCP settings
4. Check for error messages in the MCP panel
5. Run validation: \`./generate-mcp-config.sh --validate\`

### Environment variables not working

- Ensure variable names match exactly (case-sensitive)
- Check for extra spaces or quotes
- Verify the `.env` file is in the same directory as `.mcp.json`

### Local Server Won't Start

**Symptoms:** Server shows as "disconnected" or "error" in Claude Code

**Solutions:**
1. Check if required runtime is installed:
   - Node.js servers: \`node --version\`
   - Python servers: \`python3 --version\`
   - Check server-specific requirements in \`.env\` comments
2. Verify dependencies are installed:
   - Node.js: Run \`npm install\` in server directory
   - Python: Run \`pip install -r requirements.txt\` or \`uv sync\`
3. Check if port is already in use:
   - Find process: \`lsof -i :PORT_NUMBER\`
   - Kill process: \`kill \$(lsof -t -i:PORT_NUMBER)\`
4. Check server logs for error messages

### SSL Certificate Errors

**Symptoms:** \`SELF_SIGNED_CERT_IN_CHAIN\`, \`SSL certificate problem\`, \`fetch failed\`

**Common Causes:**
- Corporate SSL inspection proxy (Cloudflare Gateway)
- Self-signed certificates
- Missing CA certificates

**Solutions for Atlassian MCP:**
1. Extract Cloudflare Gateway certificate from browser
2. Add to system CA bundle:
   \`\`\`bash
   cat cloudflare-cert.pem >> ~/Development/.ssl-certs/system-ca-bundle.pem
   export NODE_EXTRA_CA_CERTS=~/Development/.ssl-certs/system-ca-bundle.pem
   \`\`\`
3. Restart Claude Code

**Solutions for Google MCP (ID.me):**
1. Export system certificates:
   \`\`\`bash
   mkdir -p ~/Development/.ssl-certs
   security find-certificate -a -p /System/Library/Keychains/SystemRootCertificates.keychain > ~/Development/.ssl-certs/system-ca-bundle.pem
   \`\`\`
2. Set environment variable:
   \`\`\`bash
   export NODE_EXTRA_CA_CERTS=~/Development/.ssl-certs/system-ca-bundle.pem
   \`\`\`
3. Ensure connected to ID.me VPN
4. Restart Claude Code

### Permission Denied Errors

- Check file permissions: \`ls -la .mcp.json .env\`
- Ensure files are readable: \`chmod 644 .mcp.json\`
- Ensure \`.env\` is secure: \`chmod 600 .env\`

### Authentication Failures

1. Verify token format (e.g., \`xoxp-\` for Slack, \`ghp_\` for GitHub)
2. Check token hasn't expired
3. Verify token has required scopes (see \`.env\` comments)
4. Regenerate token if needed

## Support

For server-specific setup instructions, check the comments in the \`.env\` file.

To validate your configuration and check for issues:
\`\`\`bash
./generate-mcp-config.sh --validate
\`\`\`

EOF
        log_success "Generated README.md"
    fi

    # Summary
    echo ""
    echo "========================================="
    log_success "Generation Complete!"
    echo "========================================="
    echo ""
    log_info "Processed: $success_count server(s)"
    if [ $failure_count -gt 0 ]; then
        log_warning "Failed: $failure_count server(s)"
    fi
    log_info "Output directory: $OUTPUT_DIR"
    echo ""
    log_info "Generated files:"
    echo "  - .mcp.json (Claude Code configuration)"
    echo "  - .env (environment variables)"
    echo "  - README.md (setup instructions)"
    echo ""
    log_info "Next steps:"
    echo "  1. Edit .env and add your credentials"
    echo "     (On macOS: Open TextEdit, press Cmd+O, then Cmd+Shift+G to find hidden files)"
    echo "  2. Run 'claude' in this directory"
    echo "  3. Type '/mcp' to see configured servers"
    echo ""

    # Run post-generation validation if requested
    run_post_generation_validation "$json_file" "${servers_to_process[@]}"
}

# ============================================================
# MAIN ENTRY POINT
# ============================================================

main() {
    parse_args "$@"

    log_info "MCP Configuration Generator v2.0.0 (Claude Code Edition)"
    echo ""

    if ! generate_configs "$INPUT_FILE"; then
        log_error "Generation failed"
        exit 1
    fi

    exit 0
}

# Run main function
main "$@"

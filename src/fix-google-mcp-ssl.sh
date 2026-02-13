#!/bin/bash
# Fix Google MCP SSL Certificate Issues
# Exports system certificates without requiring Homebrew or sudo
# Alternative to openssl-osx-ca package for users without admin rights

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

GOOGLE_MCP_URL="https://google-workspace.mcp.idme.co/mcp"
CA_BUNDLE_DIR="$HOME/Development/.ssl-certs"
CA_BUNDLE_FILE="$CA_BUNDLE_DIR/system-ca-bundle.pem"

echo -e "${BLUE}=========================================${NC}"
echo -e "${BLUE}  Google MCP SSL Certificate Fix${NC}"
echo -e "${BLUE}  (No Homebrew/sudo required)${NC}"
echo -e "${BLUE}=========================================${NC}"
echo ""

# Step 1: Test current connection
echo -e "${BLUE}Step 1: Testing current connection...${NC}"
if curl -sSf --max-time 5 "$GOOGLE_MCP_URL" > /dev/null 2>&1; then
    echo -e "${GREEN}✓${NC} Connection already works! No fix needed."
    exit 0
fi

# Test if it's an SSL issue
if NODE_TLS_REJECT_UNAUTHORIZED=0 node -e "fetch('$GOOGLE_MCP_URL').then(() => process.exit(0)).catch(() => process.exit(1))" 2>/dev/null; then
    echo -e "${YELLOW}⚠${NC}  SSL certificate issue detected"
else
    echo -e "${RED}✗${NC} Connection failed (not an SSL issue)"
    echo ""
    echo "Please check:"
    echo "  1. Are you connected to ID.me VPN?"
    echo "  2. Is the Google MCP service running?"
    echo "  3. Network connectivity?"
    exit 1
fi
echo ""

# Step 2: Setup directory
echo -e "${BLUE}Step 2: Setting up certificate directory...${NC}"
mkdir -p "$CA_BUNDLE_DIR"
echo -e "${GREEN}✓${NC} Directory: $CA_BUNDLE_DIR"
echo ""

# Backup existing bundle
if [ -f "$CA_BUNDLE_FILE" ]; then
    BACKUP_FILE="${CA_BUNDLE_FILE}.backup.$(date +%Y%m%d-%H%M%S)"
    cp "$CA_BUNDLE_FILE" "$BACKUP_FILE"
    echo -e "${GREEN}✓${NC} Backed up existing bundle to: $(basename $BACKUP_FILE)"
fi

# Step 3: Export system certificates (no sudo required)
echo -e "${BLUE}Step 3: Exporting system certificates...${NC}"
echo "This may take a moment..."
echo ""

# Export from SystemRootCertificates keychain
echo -n "  • Exporting system root certificates... "
if security find-certificate -a -p /System/Library/Keychains/SystemRootCertificates.keychain > "$CA_BUNDLE_FILE" 2>/dev/null; then
    echo -e "${GREEN}✓${NC}"
else
    echo -e "${RED}✗${NC}"
    echo "Error: Failed to export system root certificates"
    exit 1
fi

# Export from System keychain (additional trusted certs)
echo -n "  • Exporting system keychain certificates... "
TEMP_SYSTEM_CERTS=$(mktemp)
if security find-certificate -a -p /Library/Keychains/System.keychain > "$TEMP_SYSTEM_CERTS" 2>/dev/null; then
    cat "$TEMP_SYSTEM_CERTS" >> "$CA_BUNDLE_FILE"
    rm "$TEMP_SYSTEM_CERTS"
    echo -e "${GREEN}✓${NC}"
else
    rm "$TEMP_SYSTEM_CERTS"
    echo -e "${YELLOW}⚠${NC} (skipped - not accessible)"
fi

# Export from user's login keychain (corporate/custom certs)
echo -n "  • Exporting login keychain certificates... "
TEMP_LOGIN_CERTS=$(mktemp)
if security find-certificate -a -p ~/Library/Keychains/login.keychain-db > "$TEMP_LOGIN_CERTS" 2>/dev/null; then
    cat "$TEMP_LOGIN_CERTS" >> "$CA_BUNDLE_FILE"
    rm "$TEMP_LOGIN_CERTS"
    echo -e "${GREEN}✓${NC}"
else
    rm "$TEMP_LOGIN_CERTS"
    echo -e "${YELLOW}⚠${NC} (no custom certs)"
fi

# Count certificates
CERT_COUNT=$(grep -c "BEGIN CERTIFICATE" "$CA_BUNDLE_FILE" || echo "0")
echo ""
echo -e "${GREEN}✓${NC} Exported ${CERT_COUNT} certificates to bundle"
echo ""

# Step 4: Configure environment variables
echo -e "${BLUE}Step 4: Configuring environment variables...${NC}"
echo ""

# Detect shell
SHELL_RC=""
if [ -n "$ZSH_VERSION" ] || [ "$SHELL" = "/bin/zsh" ] || [ "$SHELL" = "/usr/bin/zsh" ]; then
    SHELL_RC="$HOME/.zshrc"
    SHELL_NAME="zsh"
elif [ -n "$BASH_VERSION" ] || [ "$SHELL" = "/bin/bash" ] || [ "$SHELL" = "/usr/bin/bash" ]; then
    if [ -f "$HOME/.bash_profile" ]; then
        SHELL_RC="$HOME/.bash_profile"
    else
        SHELL_RC="$HOME/.bashrc"
    fi
    SHELL_NAME="bash"
else
    SHELL_RC="$HOME/.profile"
    SHELL_NAME="your shell"
fi

# Export for current session
export SSL_CERT_FILE="$CA_BUNDLE_FILE"
export REQUESTS_CA_BUNDLE="$CA_BUNDLE_FILE"
export NODE_EXTRA_CA_CERTS="$CA_BUNDLE_FILE"

echo -e "${GREEN}✓${NC} Set for current session"
echo ""

# Check if already in shell config
if [ -f "$SHELL_RC" ] && grep -q "NODE_EXTRA_CA_CERTS.*$CA_BUNDLE_FILE" "$SHELL_RC" 2>/dev/null; then
    echo -e "${GREEN}✓${NC} Environment variables already in $SHELL_RC"
else
    echo "Add these lines to your $SHELL_RC:"
    echo ""
    echo -e "${YELLOW}# MCP SSL Certificate Bundle${NC}"
    echo -e "${YELLOW}export SSL_CERT_FILE=\"$CA_BUNDLE_FILE\"${NC}"
    echo -e "${YELLOW}export REQUESTS_CA_BUNDLE=\"\$SSL_CERT_FILE\"${NC}"
    echo -e "${YELLOW}export NODE_EXTRA_CA_CERTS=\"\$SSL_CERT_FILE\"${NC}"
    echo ""

    read -p "Would you like to add these automatically? (y/N): " -n 1 -r
    echo ""
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        cat >> "$SHELL_RC" << EOF

# MCP SSL Certificate Bundle (added by fix-google-mcp-ssl.sh)
export SSL_CERT_FILE="$CA_BUNDLE_FILE"
export REQUESTS_CA_BUNDLE="\$SSL_CERT_FILE"
export NODE_EXTRA_CA_CERTS="\$SSL_CERT_FILE"
EOF
        echo -e "${GREEN}✓${NC} Added to $SHELL_RC"
        echo ""
        echo "Run: ${YELLOW}source $SHELL_RC${NC} (or restart terminal)"
    else
        echo "Please add manually to persist across sessions"
    fi
fi
echo ""

# Step 5: Verify the fix
echo -e "${BLUE}Step 5: Verifying fix...${NC}"

# Test with Node.js
echo -n "  • Testing with Node.js... "
if node -e "fetch('$GOOGLE_MCP_URL').then(() => {console.log(''); process.exit(0);}).catch(e => {console.error('Failed:', e.message); process.exit(1);})" 2>&1 | grep -q "Failed:"; then
    echo -e "${YELLOW}⚠${NC}"
    echo ""
    echo "Node.js test failed. This might be expected if:"
    echo "  • You're not on ID.me VPN"
    echo "  • The service requires authentication"
    echo "  • Additional certificates are needed"
else
    echo -e "${GREEN}✓${NC}"
fi

# Test with curl
echo -n "  • Testing with curl... "
if curl -sSf --max-time 5 "$GOOGLE_MCP_URL" > /dev/null 2>&1; then
    echo -e "${GREEN}✓${NC}"
    echo ""
    echo -e "${GREEN}✓✓✓ SUCCESS! Google MCP SSL issue fixed!${NC}"
else
    ERROR_MSG=$(curl -sS --max-time 5 "$GOOGLE_MCP_URL" 2>&1 || true)
    echo -e "${YELLOW}⚠${NC}"
    echo ""
    if echo "$ERROR_MSG" | grep -q "SSL certificate problem\|CERTIFICATE"; then
        echo -e "${YELLOW}Still seeing SSL errors. Additional steps may be needed:${NC}"
        echo ""
        echo "1. Check if you're on ID.me VPN"
        echo "2. Verify ID.me corporate certificates are in System Keychain:"
        echo "   open /Applications/Utilities/Keychain\\ Access.app"
        echo "3. Look for ID.me or corporate CA certificates"
        echo "4. If missing, contact IT for certificate installation"
        echo ""
        echo "5. After adding certificates, re-run this script to re-export"
    else
        echo "SSL issue resolved, but service may require:"
        echo "  • VPN connection to ID.me network"
        echo "  • Authentication credentials"
        echo "  • Service to be running"
    fi
fi
echo ""

# Step 6: Summary
echo -e "${BLUE}=========================================${NC}"
echo -e "${GREEN}  Certificate Export Complete${NC}"
echo -e "${BLUE}=========================================${NC}"
echo ""
echo "Summary:"
echo "  • Certificate bundle: $CA_BUNDLE_FILE"
echo "  • Certificates exported: $CERT_COUNT"
echo "  • Environment variables set for current session"
echo ""
echo "Next steps:"
echo "  1. Restart your terminal (or run: source $SHELL_RC)"
echo "  2. Restart Claude Code"
echo "  3. Ensure you're connected to ID.me VPN"
echo "  4. Test with: /mcp in Claude Code"
echo ""
echo "To update certificates in the future, simply re-run:"
echo "  ./src/fix-google-mcp-ssl.sh"
echo ""

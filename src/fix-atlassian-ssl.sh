#!/bin/bash
# Fix Atlassian MCP SSL Certificate Issues
# Extracts and adds missing SSL certificates caused by Cloudflare Gateway or corporate proxies

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

ATLASSIAN_HOST="mcp.atlassian.com"
ATLASSIAN_URL="https://mcp.atlassian.com/v1/mcp"
CA_BUNDLE_DIR="$HOME/Development/.ssl-certs"
CA_BUNDLE_FILE="$CA_BUNDLE_DIR/system-ca-bundle.pem"

echo -e "${BLUE}=========================================${NC}"
echo -e "${BLUE}  Atlassian MCP SSL Certificate Fix${NC}"
echo -e "${BLUE}=========================================${NC}"
echo ""

# Step 1: Diagnose
echo -e "${BLUE}Step 1: Diagnosing SSL issue...${NC}"
if NODE_TLS_REJECT_UNAUTHORIZED=0 node -e "fetch('$ATLASSIAN_URL').then(r => console.log('Status:', r.status)).catch(e => process.exit(1))" 2>/dev/null; then
    echo -e "${YELLOW}⚠${NC}  SSL certificate issue detected (connection works without cert validation)"
else
    echo -e "${RED}✗${NC} Connection failed even without cert validation"
    echo "This might not be an SSL certificate issue. Check:"
    echo "  - Network connectivity"
    echo "  - Atlassian service status"
    exit 1
fi
echo ""

# Step 2: Extract certificate
echo -e "${BLUE}Step 2: Extracting missing certificate...${NC}"
CERT_OUTPUT=$(node << 'EOF'
const tls = require('tls');
const socket = tls.connect({
  host: 'mcp.atlassian.com',
  port: 443,
  servername: 'mcp.atlassian.com',
  rejectUnauthorized: false
}, () => {
  const cert = socket.getPeerCertificate(true);
  let current = cert.issuerCertificate;
  if (current && current.raw) {
    const pem = '-----BEGIN CERTIFICATE-----\n' +
      current.raw.toString('base64').match(/.{1,64}/g).join('\n') +
      '\n-----END CERTIFICATE-----\n';
    console.log(pem);
  }
  socket.end();
  process.exit(0);
});
EOF
)

if [ -z "$CERT_OUTPUT" ]; then
    echo -e "${RED}✗${NC} Failed to extract certificate"
    exit 1
fi

echo -e "${GREEN}✓${NC} Certificate extracted"
echo ""

# Step 3: Setup CA bundle directory
echo -e "${BLUE}Step 3: Setting up CA bundle...${NC}"
mkdir -p "$CA_BUNDLE_DIR"

# Backup existing bundle if it exists
if [ -f "$CA_BUNDLE_FILE" ]; then
    BACKUP_FILE="${CA_BUNDLE_FILE}.backup.$(date +%Y%m%d-%H%M%S)"
    cp "$CA_BUNDLE_FILE" "$BACKUP_FILE"
    echo -e "${GREEN}✓${NC} Backed up existing bundle to: $BACKUP_FILE"
else
    # Create initial bundle from system certificates
    echo -e "${BLUE}ℹ${NC}  Creating initial CA bundle from system certificates..."
    security find-certificate -a -p /System/Library/Keychains/SystemRootCertificates.keychain > "$CA_BUNDLE_FILE"
    echo -e "${GREEN}✓${NC} Created initial CA bundle"
fi
echo ""

# Step 4: Add certificate
echo -e "${BLUE}Step 4: Adding certificate to CA bundle...${NC}"
echo "$CERT_OUTPUT" >> "$CA_BUNDLE_FILE"
echo -e "${GREEN}✓${NC} Certificate added to: $CA_BUNDLE_FILE"
echo ""

# Step 5: Set environment variable
echo -e "${BLUE}Step 5: Setting up environment...${NC}"
echo ""
echo "Add this to your shell profile (~/.bashrc, ~/.zshrc, etc.):"
echo -e "${YELLOW}export NODE_EXTRA_CA_CERTS=$CA_BUNDLE_FILE${NC}"
echo ""

# Export for current session
export NODE_EXTRA_CA_CERTS="$CA_BUNDLE_FILE"
echo -e "${GREEN}✓${NC} Set for current session"
echo ""

# Step 6: Verify
echo -e "${BLUE}Step 6: Verifying fix...${NC}"
if node -e "fetch('$ATLASSIAN_URL').then(r => console.log('Status:', r.status)).catch(e => {console.error(e.message); process.exit(1);})" 2>&1 | grep -q "Status:"; then
    echo -e "${GREEN}✓✓✓ SUCCESS! Atlassian MCP SSL issue fixed!${NC}"
    echo ""
    echo "Next steps:"
    echo "  1. Add export to your shell profile (see Step 5 above)"
    echo "  2. Restart Claude Code"
    echo "  3. Test connection with: /mcp in Claude Code"
else
    echo -e "${YELLOW}⚠${NC}  Fix applied but verification failed"
    echo "You may need to:"
    echo "  - Restart your terminal"
    echo "  - Restart Claude Code"
    echo "  - Ensure NODE_EXTRA_CA_CERTS is set correctly"
fi
echo ""

echo -e "${BLUE}=========================================${NC}"
echo -e "${GREEN}  Certificate Fix Complete${NC}"
echo -e "${BLUE}=========================================${NC}"

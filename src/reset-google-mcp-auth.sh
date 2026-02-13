#!/bin/bash
# Reset Google MCP Authentication
# Clears authentication data and provides re-authentication instructions

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

GOOGLE_MCP_URL="https://google-workspace.mcp.idme.co/mcp"
GOOGLE_MCP_NAME="google-mcp"

echo -e "${BLUE}=========================================${NC}"
echo -e "${BLUE}  Google MCP Authentication Reset${NC}"
echo -e "${BLUE}=========================================${NC}"
echo ""

# Common locations where MCP servers store auth data
AUTH_LOCATIONS=(
    "$HOME/.config/mcp/auth/$GOOGLE_MCP_NAME"
    "$HOME/.config/claude/mcp_auth/$GOOGLE_MCP_NAME"
    "$HOME/.claude/mcp_auth/$GOOGLE_MCP_NAME"
    "$HOME/Library/Application Support/Claude/mcp_auth/$GOOGLE_MCP_NAME"
    "$HOME/.config/mcp-auth/$GOOGLE_MCP_NAME"
)

# Step 1: Clear authentication data
echo -e "${BLUE}Step 1: Clearing authentication data...${NC}"
echo ""

auth_found=false
for auth_path in "${AUTH_LOCATIONS[@]}"; do
    if [ -f "$auth_path" ] || [ -d "$auth_path" ]; then
        echo -n "  • Found auth data at: $auth_path ... "
        rm -rf "$auth_path"
        echo -e "${GREEN}✓ Removed${NC}"
        auth_found=true
    fi
done

# Also check for any files containing google-mcp
echo ""
echo "Searching for Google MCP auth files..."
find "$HOME/.config" -type f -name "*google*mcp*" 2>/dev/null | while read -r file; do
    echo -n "  • Found: $file ... "
    read -p "Remove? (y/N): " -n 1 -r
    echo ""
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        rm -f "$file"
        echo -e "    ${GREEN}✓ Removed${NC}"
        auth_found=true
    fi
done

find "$HOME/Library/Application Support/Claude" -type f -name "*google*mcp*" 2>/dev/null | while read -r file; do
    echo -n "  • Found: $file ... "
    read -p "Remove? (y/N): " -n 1 -r
    echo ""
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        rm -f "$file"
        echo -e "    ${GREEN}✓ Removed${NC}"
        auth_found=true
    fi
done

if [ "$auth_found" = false ]; then
    echo -e "${YELLOW}⚠${NC}  No authentication data found in common locations"
    echo "  (This is normal if you haven't authenticated yet)"
fi
echo ""

# Step 2: Clear Claude Code cache
echo -e "${BLUE}Step 2: Clearing Claude Code MCP cache...${NC}"
CLAUDE_CACHE_DIRS=(
    "$HOME/Library/Caches/Claude"
    "$HOME/.cache/claude"
)

for cache_dir in "${CLAUDE_CACHE_DIRS[@]}"; do
    if [ -d "$cache_dir" ]; then
        echo -n "  • Clearing cache: $cache_dir ... "
        rm -rf "$cache_dir/mcp"* 2>/dev/null || true
        echo -e "${GREEN}✓ Cleared${NC}"
    fi
done
echo ""

# Step 3: Verify server is accessible
echo -e "${BLUE}Step 3: Verifying Google MCP server is accessible...${NC}"
if curl -sSf --max-time 5 "$GOOGLE_MCP_URL" > /dev/null 2>&1; then
    echo -e "${GREEN}✓${NC} Server is accessible"
elif curl -sS --max-time 5 "$GOOGLE_MCP_URL" 2>&1 | grep -q "401\|403"; then
    echo -e "${YELLOW}⚠${NC}  Server returned 401/403 (needs authentication - this is expected)"
else
    echo -e "${RED}✗${NC} Server is not accessible"
    echo ""
    echo "Please verify:"
    echo "  1. You are connected to ID.me VPN"
    echo "  2. The Google MCP service is running"
    echo "  3. Your network connectivity"
    echo ""
    echo "If SSL errors persist, run: ./src/fix-google-mcp-ssl.sh"
fi
echo ""

# Step 4: Re-authentication instructions
echo -e "${BLUE}=========================================${NC}"
echo -e "${GREEN}  Authentication Cleared!${NC}"
echo -e "${BLUE}=========================================${NC}"
echo ""
echo -e "${YELLOW}Next Steps: Re-authenticate with Google MCP${NC}"
echo ""
echo "1. Restart Claude Code:"
echo "   • Close Claude Code completely"
echo "   • Reopen Claude Code"
echo ""
echo "2. Trigger authentication:"
echo "   • Type: ${YELLOW}/mcp${NC}"
echo "   • Look for 'google-mcp' in the server list"
echo "   • Click on it or try to use it"
echo ""
echo "3. Follow authentication prompts:"
echo "   • A browser window should open"
echo "   • Sign in with your ID.me Google Workspace account"
echo "   • Grant necessary permissions"
echo "   • Return to Claude Code"
echo ""
echo "4. Verify authentication:"
echo "   • Try a Google MCP command like:"
echo "     ${YELLOW}\"List my recent Gmail messages\"${NC}"
echo "     ${YELLOW}\"Show my calendar events for today\"${NC}"
echo ""
echo -e "${BLUE}Troubleshooting:${NC}"
echo ""
echo "If authentication still fails:"
echo "  • Check VPN connection to ID.me"
echo "  • Verify you have Google Workspace access"
echo "  • Check Claude Code logs for error messages"
echo "  • Contact IT support if permissions are missing"
echo ""
echo "If you see SSL certificate errors:"
echo "  • Run: ${YELLOW}./src/fix-google-mcp-ssl.sh${NC}"
echo ""
echo "To check your .mcp.json configuration:"
echo "  • Run: ${YELLOW}cat .mcp.json | jq '.mcpServers.\"google-mcp\"'${NC}"
echo ""

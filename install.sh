#!/bin/bash
# Installation script for MCP Configuration Generator for Claude Code
# Installs the generator globally for easy access from anywhere

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="${INSTALL_DIR:-$HOME/.local/bin}"
SCRIPT_NAME="mcp-gen"

echo -e "${BLUE}=========================================${NC}"
echo -e "${BLUE}  MCP Generator for Claude Code${NC}"
echo -e "${BLUE}=========================================${NC}"
echo ""

# Check if script exists
if [ ! -f "$SCRIPT_DIR/src/generate-mcp-config.sh" ]; then
    echo -e "${RED}✗${NC} generate-mcp-config.sh not found in $SCRIPT_DIR/src"
    exit 1
fi

# Create install directory if it doesn't exist
if [ ! -d "$INSTALL_DIR" ]; then
    echo -e "${BLUE}ℹ${NC} Creating directory: $INSTALL_DIR"
    mkdir -p "$INSTALL_DIR"
fi

# Copy main script
echo -e "${BLUE}ℹ${NC} Installing to: $INSTALL_DIR/$SCRIPT_NAME"
cp "$SCRIPT_DIR/src/generate-mcp-config.sh" "$INSTALL_DIR/$SCRIPT_NAME"
chmod +x "$INSTALL_DIR/$SCRIPT_NAME"

# Copy helper scripts
if [ -f "$SCRIPT_DIR/src/fix-atlassian-ssl.sh" ]; then
    echo -e "${BLUE}ℹ${NC} Installing helper: fix-atlassian-ssl"
    cp "$SCRIPT_DIR/src/fix-atlassian-ssl.sh" "$INSTALL_DIR/fix-atlassian-ssl"
    chmod +x "$INSTALL_DIR/fix-atlassian-ssl"
fi

if [ -f "$SCRIPT_DIR/src/fix-google-mcp-ssl.sh" ]; then
    echo -e "${BLUE}ℹ${NC} Installing helper: fix-google-mcp-ssl"
    cp "$SCRIPT_DIR/src/fix-google-mcp-ssl.sh" "$INSTALL_DIR/fix-google-mcp-ssl"
    chmod +x "$INSTALL_DIR/fix-google-mcp-ssl"
fi

if [ -f "$SCRIPT_DIR/src/reset-google-mcp-auth.sh" ]; then
    echo -e "${BLUE}ℹ${NC} Installing helper: reset-google-mcp-auth"
    cp "$SCRIPT_DIR/src/reset-google-mcp-auth.sh" "$INSTALL_DIR/reset-google-mcp-auth"
    chmod +x "$INSTALL_DIR/reset-google-mcp-auth"
fi

echo -e "${GREEN}✓${NC} Installed successfully!"
echo ""

# Check if directory is in PATH
if [[ ":$PATH:" == *":$INSTALL_DIR:"* ]]; then
    echo -e "${GREEN}✓${NC} $INSTALL_DIR is already in your PATH"
else
    echo -e "${YELLOW}⚠${NC}  $INSTALL_DIR is not in your PATH"
    echo ""
    echo "To add it, run one of the following commands:"
    echo ""
    echo "  # For bash:"
    echo "  echo 'export PATH=\"\$HOME/.local/bin:\$PATH\"' >> ~/.bashrc"
    echo "  source ~/.bashrc"
    echo ""
    echo "  # For zsh:"
    echo "  echo 'export PATH=\"\$HOME/.local/bin:\$PATH\"' >> ~/.zshrc"
    echo "  source ~/.zshrc"
    echo ""
fi

echo -e "${BLUE}=========================================${NC}"
echo -e "${GREEN}  Installation Complete!${NC}"
echo -e "${BLUE}=========================================${NC}"
echo ""
echo "Usage:"
echo "  $SCRIPT_NAME --help"
echo "  $SCRIPT_NAME                  # Generate from current directory"
echo "  $SCRIPT_NAME --servers slack,github"
echo ""
echo "Workflow:"
echo "  1. Run: $SCRIPT_NAME"
echo "  2. Edit .env file with your credentials"
echo "     (On macOS: Open TextEdit, press Cmd+O, then Cmd+Shift+G to find hidden files)"
echo "  3. Run Claude Code and type /mcp"
echo "  4. See all configured MCP servers!"
echo ""
echo "Examples:"
echo "  # Generate .mcp.json and .env in current directory"
echo "  cd /path/to/project && $SCRIPT_NAME"
echo ""
echo "  # Generate for specific servers only"
echo "  $SCRIPT_NAME --servers slack,github"
echo ""
echo "  # Include disabled servers"
echo "  $SCRIPT_NAME --include-disabled"
echo ""

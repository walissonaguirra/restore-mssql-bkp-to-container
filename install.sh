#!/bin/bash

# ------------------------------------------------------------------------------
# install.sh - Script de instalação do restore-mssql
#
# Instala o restore-tui.sh como comando global 'restore-mssql' no sistema
#
# Uso: ./install.sh
#
# Autor: Walisson Aguirra
# Email: walissonaguirra@proton.me
# ------------------------------------------------------------------------------

set -e

# Cores
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Variáveis
INSTALL_DIR="/usr/local/bin"
COMMAND_NAME="restore-mssql"
CONFIG_DIR="$HOME/.config/restore-mssql"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}  Instalador do SQL Server Restore TUI${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""

# ------------------------------------------------------------------------------
# Verificar se o script restore-tui.sh existe
# ------------------------------------------------------------------------------
if [ ! -f "$SCRIPT_DIR/restore-tui.sh" ]; then
    echo -e "${RED}Erro: restore-tui.sh não encontrado em $SCRIPT_DIR${NC}"
    exit 1
fi

# ------------------------------------------------------------------------------
# Verificar dependências
# ------------------------------------------------------------------------------
echo -e "${BLUE}[1/5]${NC} Verificando dependências..."
echo ""

MISSING_DEPS=()

if ! command -v gum >/dev/null 2>&1; then
    MISSING_DEPS+=("gum")
fi

if ! command -v yq >/dev/null 2>&1; then
    MISSING_DEPS+=("yq")
fi

if ! command -v pv >/dev/null 2>&1; then
    MISSING_DEPS+=("pv")
fi

if ! command -v podman >/dev/null 2>&1 && ! command -v docker >/dev/null 2>&1; then
    MISSING_DEPS+=("podman ou docker")
fi

if [ ${#MISSING_DEPS[@]} -ne 0 ]; then
    echo -e "${RED}Dependências faltando:${NC}"
    for dep in "${MISSING_DEPS[@]}"; do
        echo -e "  ${RED}✗${NC} $dep"
    done
    echo ""
    echo -e "${YELLOW}Instruções de instalação:${NC}"
    echo ""
    echo -e "${BLUE}Arch Linux / Manjaro:${NC}"
    echo "  yay -S gum"
    echo "  sudo pacman -S yq pv podman"
    echo ""
    echo -e "${BLUE}Ubuntu / Debian:${NC}"
    echo "  # gum"
    echo "  sudo mkdir -p /etc/apt/keyrings"
    echo "  curl -fsSL https://repo.charm.sh/apt/gpg.key | sudo gpg --dearmor -o /etc/apt/keyrings/charm.gpg"
    echo "  echo \"deb [signed-by=/etc/apt/keyrings/charm.gpg] https://repo.charm.sh/apt/ * *\" | sudo tee /etc/apt/sources.list.d/charm.list"
    echo "  sudo apt update && sudo apt install gum"
    echo ""
    echo "  # yq"
    echo "  sudo snap install yq"
    echo ""
    echo "  # pv e podman"
    echo "  sudo apt install pv podman"
    echo ""
    echo -e "${BLUE}Fedora:${NC}"
    echo "  sudo dnf install gum yq pv podman"
    echo ""
    exit 1
fi

echo -e "${GREEN}✓${NC} Todas as dependências estão instaladas"
echo ""

# ------------------------------------------------------------------------------
# Copiar executável
# ------------------------------------------------------------------------------
echo -e "${BLUE}[2/5]${NC} Instalando comando '$COMMAND_NAME'..."

if [ -f "$INSTALL_DIR/$COMMAND_NAME" ]; then
    echo -e "${YELLOW}Comando já existe. Substituindo...${NC}"
    sudo rm -f "$INSTALL_DIR/$COMMAND_NAME"
fi

sudo cp "$SCRIPT_DIR/restore-tui.sh" "$INSTALL_DIR/$COMMAND_NAME"
sudo chmod +x "$INSTALL_DIR/$COMMAND_NAME"

if [ $? -eq 0 ]; then
    echo -e "${GREEN}✓${NC} Comando instalado em $INSTALL_DIR/$COMMAND_NAME"
else
    echo -e "${RED}✗${NC} Falha ao instalar comando"
    exit 1
fi

echo ""

# ------------------------------------------------------------------------------
# Criar diretório de configuração
# ------------------------------------------------------------------------------
echo -e "${BLUE}[3/5]${NC} Configurando diretório de configuração..."

if [ ! -d "$CONFIG_DIR" ]; then
    mkdir -p "$CONFIG_DIR"
    echo -e "${GREEN}✓${NC} Diretório criado: $CONFIG_DIR"
else
    echo -e "${GREEN}✓${NC} Diretório já existe: $CONFIG_DIR"
fi

echo ""

# ------------------------------------------------------------------------------
# Copiar configuração de exemplo
# ------------------------------------------------------------------------------
echo -e "${BLUE}[4/5]${NC} Configurando arquivo de exemplo..."

if [ ! -f "$CONFIG_DIR/config.yml" ]; then
    if [ -f "$SCRIPT_DIR/config.example.yml" ]; then
        cp "$SCRIPT_DIR/config.example.yml" "$CONFIG_DIR/config.yml"
        echo -e "${GREEN}✓${NC} Configuração criada: $CONFIG_DIR/config.yml"
    else
        echo -e "${YELLOW}⚠${NC} config.example.yml não encontrado, será criado no primeiro uso"
    fi
else
    echo -e "${GREEN}✓${NC} Configuração já existe (mantida)"
fi

echo ""

# ------------------------------------------------------------------------------
# Verificar instalação
# ------------------------------------------------------------------------------
echo -e "${BLUE}[5/5]${NC} Verificando instalação..."

if command -v restore-mssql >/dev/null 2>&1; then
    echo -e "${GREEN}✓${NC} Comando 'restore-mssql' está disponível no PATH"
else
    echo -e "${RED}✗${NC} Comando não encontrado no PATH"
    echo -e "${YELLOW}Tente adicionar $INSTALL_DIR ao seu PATH${NC}"
    exit 1
fi

echo ""

# ------------------------------------------------------------------------------
# Sucesso
# ------------------------------------------------------------------------------
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}  Instalação concluída com sucesso!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo -e "${BLUE}Para usar:${NC}"
echo "  1. Navegue até um diretório com compose.yml"
echo "  2. Execute: ${GREEN}restore-mssql${NC}"
echo ""
echo -e "${BLUE}Configuração:${NC}"
echo "  Edite: ${GREEN}$CONFIG_DIR/config.yml${NC}"
echo ""
echo -e "${BLUE}Desinstalar:${NC}"
echo "  Execute: ${GREEN}./uninstall.sh${NC}"
echo ""

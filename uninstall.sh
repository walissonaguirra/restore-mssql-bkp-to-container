#!/bin/bash

# ------------------------------------------------------------------------------
# uninstall.sh - Script de desinstalação do restore-mssql
#
# Remove o comando 'restore-mssql' do sistema
#
# Uso: ./uninstall.sh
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

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}  Desinstalador do SQL Server Restore TUI${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""

# ------------------------------------------------------------------------------
# Verificar se o comando está instalado
# ------------------------------------------------------------------------------
if [ ! -f "$INSTALL_DIR/$COMMAND_NAME" ]; then
    echo -e "${YELLOW}Comando 'restore-mssql' não está instalado${NC}"
    exit 0
fi

# ------------------------------------------------------------------------------
# Confirmar desinstalação
# ------------------------------------------------------------------------------
echo -e "${YELLOW}Esta ação irá remover:${NC}"
echo "  - Comando: $INSTALL_DIR/$COMMAND_NAME"
echo ""
echo -e "${YELLOW}Seus arquivos de configuração em $CONFIG_DIR serão mantidos.${NC}"
echo ""

read -p "Deseja continuar com a desinstalação? (s/N): " -n 1 -r
echo ""

if [[ ! $REPLY =~ ^[SsYy]$ ]]; then
    echo -e "${BLUE}Desinstalação cancelada${NC}"
    exit 0
fi

echo ""

# ------------------------------------------------------------------------------
# Remover comando
# ------------------------------------------------------------------------------
echo -e "${BLUE}[1/2]${NC} Removendo comando..."

sudo rm -f "$INSTALL_DIR/$COMMAND_NAME"

if [ $? -eq 0 ]; then
    echo -e "${GREEN}✓${NC} Comando removido: $INSTALL_DIR/$COMMAND_NAME"
else
    echo -e "${RED}✗${NC} Falha ao remover comando"
    exit 1
fi

echo ""

# ------------------------------------------------------------------------------
# Perguntar sobre configurações
# ------------------------------------------------------------------------------
echo -e "${BLUE}[2/2]${NC} Configurações..."
echo ""

if [ -d "$CONFIG_DIR" ]; then
    echo -e "${YELLOW}Deseja também remover as configurações?${NC}"
    echo "  Diretório: $CONFIG_DIR"
    echo ""
    read -p "Remover configurações? (s/N): " -n 1 -r
    echo ""

    if [[ $REPLY =~ ^[SsYy]$ ]]; then
        rm -rf "$CONFIG_DIR"
        echo -e "${GREEN}✓${NC} Configurações removidas"
    else
        echo -e "${BLUE}✓${NC} Configurações mantidas em $CONFIG_DIR"
    fi
else
    echo -e "${BLUE}✓${NC} Nenhuma configuração encontrada"
fi

echo ""

# ------------------------------------------------------------------------------
# Sucesso
# ------------------------------------------------------------------------------
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}  Desinstalação concluída!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""

if [ -d "$CONFIG_DIR" ]; then
    echo -e "${BLUE}Nota:${NC} Suas configurações foram mantidas em:"
    echo "  $CONFIG_DIR"
    echo ""
    echo "Para remover manualmente:"
    echo "  rm -rf $CONFIG_DIR"
    echo ""
fi

echo -e "${BLUE}Para reinstalar:${NC}"
echo "  ./install.sh"
echo ""

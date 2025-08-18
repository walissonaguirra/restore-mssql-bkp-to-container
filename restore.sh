#!/bin/bash

# ------------------------------------------------------------------------------
# Script para restaurar um banco de dados SQL Server a partir de um arquivo de backup.
#
# Requisitos do sistema:
# - Docker instalado e em execução
# - Contêiner do SQL Server em execução
# - Ferramentas do SQL Server (sqlcmd) instaladas no contêiner
#
# Autor: Walisson Aguirra
# Email: walissonaguirra@proton.me
# Data de criação: 03-12-2024
# ------------------------------------------------------------------------------

# Solicitar ao usuário o ID do contêiner, o nome do arquivo de backup e a senha do SQL Server
read -p "Informe o ID do contêiner: " CONTAINER_ID
read -p "Informe o caminho para o arquivo de backup (ex: cafe.bak): " BACKUP_FILE
read -sp "Informe a senha do SQL Server: " SQL_SERVER_PASSWORD
echo # Para adicionar uma nova linha após a entrada da senha

# Cria o diretório de backup no contêiner SQL Server
if sudo docker exec $CONTAINER_ID mkdir -p /var/opt/mssql/backup; then
    echo "Diretório de backup criado com sucesso."
else
    echo "Falha ao criar o diretório de backup."
    exit 1
fi

# Remover o arquivo de backup existente no contêiner, se existir
BACKUP_FILE_NAME=$(basename "$BACKUP_FILE")

if sudo docker exec $CONTAINER_ID rm -f /var/opt/mssql/backup/$BACKUP_FILE_NAME; then
    echo "Arquivo existente $BACKUP_FILE_NAME removido com sucesso do contêiner."
else
    echo "Falha ao remover o arquivo existente $BACKUP_FILE_NAME do contêiner."
    exit 1
fi

# Copia o arquivo de backup para o contêiner
if sudo docker cp $BACKUP_FILE $CONTAINER_ID:/var/opt/mssql/backup; then
    echo "Arquivo $BACKUP_FILE copiado com sucesso para o contêiner."
else
    echo "Falha ao copiar o arquivo $BACKUP_FILE para o contêiner."
    exit 1
fi

echo "Obtendo lista de arquivos do backup..."
echo "=================================================="

# Detectar a localização correta do sqlcmd
SQLCMD_PATH=""
if sudo docker exec $CONTAINER_ID test -f /opt/mssql-tools/bin/sqlcmd; then
    SQLCMD_PATH="/opt/mssql-tools/bin/sqlcmd"
elif sudo docker exec $CONTAINER_ID test -f /opt/mssql-tools18/bin/sqlcmd; then
    SQLCMD_PATH="/opt/mssql-tools18/bin/sqlcmd"
elif sudo docker exec $CONTAINER_ID which sqlcmd >/dev/null 2>&1; then
    SQLCMD_PATH=$(sudo docker exec $CONTAINER_ID which sqlcmd)
else
    echo "Erro: sqlcmd não encontrado no contêiner. Verifique se o SQL Server está instalado."
    exit 1
fi

echo "Usando sqlcmd em: $SQLCMD_PATH"

# Obter lista de arquivos do backup sem processamento excessivo
# Adicionar parâmetros para lidar com SSL em versões mais recentes do sqlcmd
if [[ "$SQLCMD_PATH" == *"tools18"* ]]; then
    # Para mssql-tools18, desabilitar verificação de certificado SSL
    OUTPUT=$(sudo docker exec $CONTAINER_ID $SQLCMD_PATH -S localhost \
       -U sa -P "$SQL_SERVER_PASSWORD" \
       -Q "RESTORE FILELISTONLY FROM DISK = '/var/opt/mssql/backup/$BACKUP_FILE_NAME'" \
       -h -1 -W -C -No)
else
    # Para versões mais antigas do sqlcmd
    OUTPUT=$(sudo docker exec $CONTAINER_ID $SQLCMD_PATH -S localhost \
       -U sa -P "$SQL_SERVER_PASSWORD" \
       -Q "RESTORE FILELISTONLY FROM DISK = '/var/opt/mssql/backup/$BACKUP_FILE_NAME'" \
       -h -1 -W)
fi

if [ $? -eq 0 ]; then
    echo "$OUTPUT"
    echo "=================================================="
    echo "Lista de arquivos do backup obtida com sucesso."
    echo ""
else
    echo "Falha ao obter a lista de arquivos do backup."
    exit 1
fi

# Extrair nomes dos arquivos lógicos automaticamente
PRIMARY_FILE=$(echo "$OUTPUT" | grep -E '\.(mdf|ndf)' | head -1 | awk '{print $1}')
LOG_FILE=$(echo "$OUTPUT" | grep -E '\.ldf' | head -1 | awk '{print $1}')

echo "Arquivos detectados automaticamente:"
echo "Arquivo de dados: $PRIMARY_FILE"
echo "Arquivo de log: $LOG_FILE"
echo ""

# Permitir que o usuário confirme ou altere os nomes
read -p "Confirma o nome do arquivo de dados [$PRIMARY_FILE] (pressione Enter para aceitar ou digite outro): " USER_PRIMARY
read -p "Confirma o nome do arquivo de log [$LOG_FILE] (pressione Enter para aceitar ou digite outro): " USER_LOG

# Use os valores fornecidos pelo usuário se não estiverem vazios
if [ ! -z "$USER_PRIMARY" ]; then
    PRIMARY_FILE="$USER_PRIMARY"
fi

if [ ! -z "$USER_LOG" ]; then
    LOG_FILE="$USER_LOG"
fi

echo "Restaurando banco de dados..."
echo "Usando arquivo de dados: $PRIMARY_FILE"
echo "Usando arquivo de log: $LOG_FILE"

# Executar o comando de restauração do banco de dados
if [[ "$SQLCMD_PATH" == *"tools18"* ]]; then
    # Para mssql-tools18, desabilitar verificação de certificado SSL
    RESTORE_RESULT=$(sudo docker exec $CONTAINER_ID $SQLCMD_PATH \
       -S localhost -U sa -P "$SQL_SERVER_PASSWORD" \
       -Q "IF EXISTS (SELECT name FROM sys.databases WHERE name = 'cafe_digital')
           BEGIN
               DROP DATABASE cafe_digital;
           END;
           RESTORE DATABASE cafe_digital_1 FROM DISK = '/var/opt/mssql/backup/$BACKUP_FILE_NAME'
           WITH MOVE '$PRIMARY_FILE' TO '/var/opt/mssql/data/cafe_digital_1.mdf',
           MOVE '$LOG_FILE' TO '/var/opt/mssql/data/cafe_digital_1.ldf', REPLACE;" \
       -C -No)
else
    # Para versões mais antigas do sqlcmd
    RESTORE_RESULT=$(sudo docker exec $CONTAINER_ID $SQLCMD_PATH \
       -S localhost -U sa -P "$SQL_SERVER_PASSWORD" \
       -Q "IF EXISTS (SELECT name FROM sys.databases WHERE name = 'cafe_digital')
           BEGIN
               DROP DATABASE cafe_digital;
           END;
           RESTORE DATABASE cafe_digital_1 FROM DISK = '/var/opt/mssql/backup/$BACKUP_FILE_NAME'
           WITH MOVE '$PRIMARY_FILE' TO '/var/opt/mssql/data/cafe_digital_1.mdf',
           MOVE '$LOG_FILE' TO '/var/opt/mssql/data/cafe_digital_1.ldf', REPLACE;")
fi

if [ $? -eq 0 ]; then
    echo "Banco de dados cafe_digital_1 restaurado com sucesso."
    echo "$RESTORE_RESULT"
else
    echo "Falha ao restaurar o banco de dados cafe_digital_1."
    echo "$RESTORE_RESULT"
    exit 1
fi

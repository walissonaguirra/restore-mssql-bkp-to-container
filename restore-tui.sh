#!/bin/bash

# ------------------------------------------------------------------------------
# restore-tui.sh - TUI para restauração de backups SQL Server em containers
#
# Requisitos do sistema:
# - gum (>= 0.13.0) - Framework TUI
# - yq (>= 4.0) - Parser YAML
# - pv - Barra de progresso para upload
# - Podman ou Docker instalado e em execução
# - Contêiner do SQL Server em execução
#
# Autor: Walisson Aguirra
# Email: walissonaguirra@proton.me
# Data de criação: 10-12-2024
# ------------------------------------------------------------------------------

set -euo pipefail

# Variáveis globais
CONFIG_DIR="$HOME/.config/restore-mssql"
GLOBAL_CONFIG_FILE="$CONFIG_DIR/config.yml"
CURRENT_DIR="$(pwd)"
CONFIG_FILE=""  # Será definido: config local ou global
YQ_VERSION=""  # Será detectado: "go" (mikefarah) ou "python" (kislyuk)

# Cores e estilos
COLOR_PRIMARY="212"
COLOR_SUCCESS="46"
COLOR_ERROR="196"
COLOR_WARNING="220"

# ------------------------------------------------------------------------------
# Função: detect_yq_version
# Detecta qual versão do yq está instalada (go ou python)
# ------------------------------------------------------------------------------
detect_yq_version() {
    local yq_help=$(yq --help 2>&1 || true)

    if echo "$yq_help" | grep -q "mikefarah\|a lightweight and portable command-line YAML"; then
        YQ_VERSION="go"
    else
        YQ_VERSION="python"
    fi
}

# ------------------------------------------------------------------------------
# Função: yq_read
# Wrapper para ler valores do YAML com compatibilidade entre versões
# Parâmetros: $1 = query, $2 = arquivo
# ------------------------------------------------------------------------------
yq_read() {
    local query="$1"
    local file="$2"

    if [ "$YQ_VERSION" = "go" ]; then
        yq eval "$query" "$file" 2>/dev/null || echo ""
    else
        # Python yq usa sintaxe jq
        yq -r "$query" "$file" 2>/dev/null || echo ""
    fi
}

# ------------------------------------------------------------------------------
# Função: check_dependencies
# Verifica se todas as dependências necessárias estão instaladas
# ------------------------------------------------------------------------------
check_dependencies() {
    local missing_deps=()

    command -v gum >/dev/null 2>&1 || missing_deps+=("gum")
    command -v yq >/dev/null 2>&1 || missing_deps+=("yq")
    command -v pv >/dev/null 2>&1 || missing_deps+=("pv")

    if ! command -v podman >/dev/null 2>&1 && ! command -v docker >/dev/null 2>&1; then
        missing_deps+=("podman ou docker")
    fi

    if [ ${#missing_deps[@]} -ne 0 ]; then
        gum style \
            --foreground $COLOR_ERROR \
            --border double \
            --padding "1 2" \
            --border-foreground $COLOR_ERROR \
            "Dependências faltando!" \
            "" \
            "Por favor, instale: ${missing_deps[*]}" \
            "" \
            "Arch/Manjaro:" \
            "  yay -S gum" \
            "  sudo pacman -S yq pv podman" \
            "" \
            "Ubuntu/Debian:" \
            "  Ver: https://github.com/charmbracelet/gum#installation" \
            "  sudo apt install pv podman" \
            "  sudo snap install yq"
        exit 1
    fi

    # Detectar versão do yq
    detect_yq_version
}

# ------------------------------------------------------------------------------
# Função: load_config
# Carrega o arquivo de configuração YAML (local ou global)
# Prioridade: config.yml no diretório atual > config global
# ------------------------------------------------------------------------------
load_config() {
    # Verificar se existe config local no projeto
    if [ -f "$CURRENT_DIR/config.yml" ]; then
        CONFIG_FILE="$CURRENT_DIR/config.yml"
        gum style --foreground $COLOR_SUCCESS "Usando configuração local: config.yml"
        echo ""
        return 0
    fi

    # Usar config global
    CONFIG_FILE="$GLOBAL_CONFIG_FILE"

    if [ ! -f "$CONFIG_FILE" ]; then
        gum style \
            --foreground $COLOR_WARNING \
            --border double \
            --padding "1 2" \
            "Configuração global não encontrada" \
            "" \
            "Criando configuração padrão em:" \
            "$CONFIG_FILE"

        mkdir -p "$CONFIG_DIR"

        cat > "$CONFIG_FILE" <<EOF
version: "1.0"
defaults:
  compose_file: "compose.yml"
  backup_dir: "./backups"
  default_container: ""
projects: []
EOF

        gum style --foreground $COLOR_SUCCESS "Configuração criada com sucesso!"
        echo ""
    fi
}

# ------------------------------------------------------------------------------
# Função: get_config_value
# Obtém um valor do arquivo de configuração
# Parâmetros: $1 = chave YAML (ex: "defaults.compose_file")
# ------------------------------------------------------------------------------
get_config_value() {
    local key="$1"

    if [ "$YQ_VERSION" = "go" ]; then
        yq eval ".$key" "$CONFIG_FILE" 2>/dev/null || echo ""
    else
        # Python yq
        yq -r ".$key // empty" "$CONFIG_FILE" 2>/dev/null || echo ""
    fi
}

# ------------------------------------------------------------------------------
# Função: detect_compose_file
# Detecta o arquivo compose.yml no diretório atual ou subdiretórios
# Retorna: caminho do arquivo ou vazio se não encontrado
# ------------------------------------------------------------------------------
detect_compose_file() {
    local default_compose=$(get_config_value "defaults.compose_file")
    local compose_file=""

    # Lista de locais comuns para buscar (ordem de prioridade)
    local search_paths=(
        "$CURRENT_DIR"
        "$CURRENT_DIR/containers"
        "$CURRENT_DIR/docker"
        "$CURRENT_DIR/.docker"
        "$CURRENT_DIR/compose"
    )

    # Lista de nomes comuns de arquivo compose
    local compose_names=(
        "compose.yml"
        "docker-compose.yml"
        "compose.yaml"
        "docker-compose.yaml"
    )

    # Se houver padrão no config, tentar primeiro
    if [ -n "$default_compose" ]; then
        for search_path in "${search_paths[@]}"; do
            if [ -f "$search_path/$default_compose" ]; then
                compose_file="$search_path/$default_compose"
                echo "$compose_file"
                return 0
            fi
        done
    fi

    # Tentar todas as combinações de paths e nomes
    for search_path in "${search_paths[@]}"; do
        for compose_name in "${compose_names[@]}"; do
            if [ -f "$search_path/$compose_name" ]; then
                compose_file="$search_path/$compose_name"
                echo "$compose_file"
                return 0
            fi
        done
    done

    echo "$compose_file"
}

# ------------------------------------------------------------------------------
# Função: detect_sql_containers
# Detecta containers SQL Server no arquivo compose
# Parâmetros: $1 = caminho do arquivo compose.yml
# Retorna: lista de nomes de serviços SQL Server (um por linha)
# ------------------------------------------------------------------------------
detect_sql_containers() {
    local compose_file="$1"
    local containers=""

    if [ "$YQ_VERSION" = "go" ]; then
        # Versão Go (mikefarah/yq)
        containers=$(yq eval '.services | to_entries | .[] | select(.value.image | contains("mssql") or contains("sqlserver") or contains("sql-server")) | .key' "$compose_file" 2>/dev/null)
    else
        # Versão Python (kislyuk/yq) - usa sintaxe jq
        containers=$(yq -r '.services | to_entries[] | select(.value.image | contains("mssql") or contains("sqlserver") or contains("sql-server")) | .key' "$compose_file" 2>/dev/null)
    fi

    # Se ainda não encontrou, usar método alternativo (iteração manual)
    if [ -z "$containers" ]; then
        if [ "$YQ_VERSION" = "go" ]; then
            local all_services=$(yq eval '.services | keys | .[]' "$compose_file" 2>/dev/null)
        else
            local all_services=$(yq -r '.services | keys[]' "$compose_file" 2>/dev/null)
        fi

        # Para cada serviço, verificar se a imagem é SQL Server
        for service in $all_services; do
            if [ "$YQ_VERSION" = "go" ]; then
                local image=$(yq eval ".services.$service.image" "$compose_file" 2>/dev/null)
            else
                local image=$(yq -r ".services.$service.image // empty" "$compose_file" 2>/dev/null)
            fi

            if [[ "$image" =~ mssql|sqlserver|sql-server ]]; then
                containers+="$service"$'\n'
            fi
        done
    fi

    # Remover linha vazia final
    containers=$(echo "$containers" | sed '/^$/d')

    echo "$containers"
}

# ------------------------------------------------------------------------------
# Função: read_sql_password
# Lê a senha SA do SQL Server do compose.yml
# Parâmetros: $1 = caminho do compose.yml, $2 = nome do serviço
# Retorna: senha ou vazio se não encontrado
# ------------------------------------------------------------------------------
read_sql_password() {
    local compose_file="$1"
    local service="$2"
    local password=""

    # Tentar ler do campo environment (formato array)
    if [ "$YQ_VERSION" = "go" ]; then
        password=$(yq eval ".services.${service}.environment[] |
                            select(. | test(\"SA_PASSWORD|MSSQL_SA_PASSWORD|ACCEPT_EULA\")) |
                            select(. | test(\"PASSWORD\"))" \
                            "$compose_file" 2>/dev/null | \
                   grep -i "PASSWORD" | head -1 | cut -d'=' -f2- | tr -d '"' | tr -d "'" || echo "")
    else
        password=$(yq -r ".services.${service}.environment[]? | select(. | test(\"SA_PASSWORD|MSSQL_SA_PASSWORD\")) // empty" \
                   "$compose_file" 2>/dev/null | \
                   grep -i "PASSWORD" | head -1 | cut -d'=' -f2- | tr -d '"' | tr -d "'" || echo "")
    fi

    # Se não encontrou, tentar formato dicionário
    if [ -z "$password" ]; then
        if [ "$YQ_VERSION" = "go" ]; then
            password=$(yq eval ".services.${service}.environment.SA_PASSWORD //
                               .services.${service}.environment.MSSQL_SA_PASSWORD" \
                               "$compose_file" 2>/dev/null | tr -d '"' | tr -d "'" || echo "")
        else
            password=$(yq -r ".services.${service}.environment.SA_PASSWORD // .services.${service}.environment.MSSQL_SA_PASSWORD // empty" \
                       "$compose_file" 2>/dev/null | tr -d '"' | tr -d "'" || echo "")
        fi
    fi

    # Se ainda não encontrou, tentar ler de env_file
    if [ -z "$password" ]; then
        if [ "$YQ_VERSION" = "go" ]; then
            local env_file=$(yq eval ".services.${service}.env_file" "$compose_file" 2>/dev/null)
        else
            local env_file=$(yq -r ".services.${service}.env_file // empty" "$compose_file" 2>/dev/null)
        fi

        if [ -n "$env_file" ] && [ "$env_file" != "null" ] && [ -f "$env_file" ]; then
            password=$(grep -E "SA_PASSWORD|MSSQL_SA_PASSWORD" "$env_file" | cut -d'=' -f2- | tr -d '"' | tr -d "'" || echo "")
        fi
    fi

    # Se a senha contém variável de ambiente com valor padrão (ex: ${VAR:-default})
    # extrair o valor padrão
    if [[ "$password" =~ \$\{[^}]*:-([^}]+)\} ]]; then
        password="${BASH_REMATCH[1]}"
    fi

    # Se a senha ainda contém variável de ambiente simples (ex: ${VAR} ou $VAR)
    # tentar expandir
    if [[ "$password" =~ ^\$\{?[A-Z_][A-Z0-9_]*\}?$ ]]; then
        # Contém variável mas sem valor padrão - não podemos resolver
        password=""
    fi

    echo "$password"
}

# ------------------------------------------------------------------------------
# Função: get_container_id
# Obtém o ID do container em execução para um serviço do compose
# Parâmetros: $1 = nome do serviço
# Retorna: ID do container ou vazio se não encontrado
# ------------------------------------------------------------------------------
get_container_id() {
    local service="$1"
    local container_runtime="podman"

    # Detectar se usa docker ou podman
    if ! command -v podman >/dev/null 2>&1; then
        container_runtime="docker"
    fi

    # Tentar obter ID pelo nome do serviço (compose cria com padrão: dir_service_1)
    local dir_name=$(basename "$CURRENT_DIR")
    local container_id=""

    # Tentar várias possibilidades de nomenclatura
    container_id=$($container_runtime ps -q -f "name=${dir_name}[-_]${service}[-_]" 2>/dev/null | head -1)

    if [ -z "$container_id" ]; then
        container_id=$($container_runtime ps -q -f "name=${service}" 2>/dev/null | head -1)
    fi

    echo "$container_id"
}

# ------------------------------------------------------------------------------
# Função: scan_backups
# Escaneia diretório por arquivos .bak e retorna informações formatadas
# Parâmetros: $1 = diretório de backups
# Retorna: lista formatada de backups (nome | tamanho | data)
# ------------------------------------------------------------------------------
scan_backups() {
    local backup_dir="$1"

    # Converter path relativo para absoluto se necessário
    if [[ ! "$backup_dir" = /* ]]; then
        backup_dir="$CURRENT_DIR/$backup_dir"
    fi

    if [ ! -d "$backup_dir" ]; then
        return 1
    fi

    # Buscar arquivos .bak e formatar saída
    find "$backup_dir" -maxdepth 1 -type f -name "*.bak" -printf "%f|%s|%TY-%Tm-%Td %TH:%TM\n" 2>/dev/null | \
        sort -t'|' -k3 -r || return 1
}

# ------------------------------------------------------------------------------
# Função: format_size
# Formata tamanho em bytes para formato legível
# Parâmetros: $1 = tamanho em bytes
# Retorna: tamanho formatado (ex: "1.5 GB")
# ------------------------------------------------------------------------------
format_size() {
    local size=$1

    if [ $size -ge 1073741824 ]; then
        echo "$(awk "BEGIN {printf \"%.2f\", $size/1073741824}") GB"
    elif [ $size -ge 1048576 ]; then
        echo "$(awk "BEGIN {printf \"%.2f\", $size/1048576}") MB"
    elif [ $size -ge 1024 ]; then
        echo "$(awk "BEGIN {printf \"%.2f\", $size/1024}") KB"
    else
        echo "$size bytes"
    fi
}

# ------------------------------------------------------------------------------
# Função: select_backup
# TUI para selecionar arquivo de backup
# Parâmetros: $1 = diretório de backups
# Retorna: caminho completo do arquivo selecionado
# ------------------------------------------------------------------------------
select_backup() {
    local backup_dir="$1"

    # Converter path relativo para absoluto
    if [[ ! "$backup_dir" = /* ]]; then
        backup_dir="$CURRENT_DIR/$backup_dir"
    fi

    # Mensagens vão para stderr para não interferir com o output
    gum style \
        --foreground $COLOR_PRIMARY \
        --bold \
        "Selecionando arquivo de backup..." >&2

    echo "" >&2

    local backups=$(scan_backups "$backup_dir")

    if [ -z "$backups" ]; then
        gum style --foreground $COLOR_ERROR "Nenhum arquivo .bak encontrado em: $backup_dir" >&2
        return 1
    fi

    # Criar opções formatadas para gum choose
    local options=()
    while IFS='|' read -r name size date; do
        local formatted_size=$(format_size "$size")
        options+=("$name ($formatted_size - $date)")
    done <<< "$backups"

    local selected=$(gum choose --header="Selecione o backup:" "${options[@]}")

    if [ -z "$selected" ]; then
        gum style --foreground $COLOR_WARNING "Nenhum backup selecionado" >&2
        return 1
    fi

    # Extrair apenas o nome do arquivo
    local backup_name=$(echo "$selected" | awk '{print $1}')
    # Retornar apenas o caminho (stdout limpo)
    echo "$backup_dir/$backup_name"
}

# ------------------------------------------------------------------------------
# Função: select_container
# TUI para selecionar container SQL Server
# Parâmetros: $1 = arquivo compose.yml
# Retorna: nome do serviço selecionado
# ------------------------------------------------------------------------------
select_container() {
    local compose_file="$1"
    local containers=$(detect_sql_containers "$compose_file")

    if [ -z "$containers" ]; then
        gum style --foreground $COLOR_ERROR "Nenhum container SQL Server encontrado no compose.yml"
        return 1
    fi

    # Contar quantos containers foram encontrados
    local count=$(echo "$containers" | wc -l)

    if [ $count -eq 1 ]; then
        # Apenas um container, selecionar automaticamente
        echo "$containers"
        return 0
    fi

    # Múltiplos containers, permitir seleção
    gum style --foreground $COLOR_PRIMARY --bold "Múltiplos containers SQL Server encontrados"
    echo ""

    local selected=$(echo "$containers" | gum choose --header="Selecione o container:")

    if [ -z "$selected" ]; then
        gum style --foreground $COLOR_WARNING "Nenhum container selecionado"
        return 1
    fi

    echo "$selected"
}

# ------------------------------------------------------------------------------
# Função: input_target_db
# TUI para entrada do nome do banco de dados de destino
# Retorna: nome do banco de dados
# ------------------------------------------------------------------------------
input_target_db() {
    # Mensagens para stderr
    gum style --foreground $COLOR_PRIMARY --bold "Nome do banco de dados de destino" >&2
    echo "" >&2

    local db_name=$(gum input --placeholder="Nome do banco de dados (ex: cafe_prod)")

    if [ -z "$db_name" ]; then
        gum style --foreground $COLOR_ERROR "Nome do banco de dados é obrigatório" >&2
        return 1
    fi

    # Retornar apenas o nome (stdout limpo)
    echo "$db_name"
}

# ------------------------------------------------------------------------------
# Função: detect_sqlcmd_path
# Detecta o caminho do sqlcmd no container
# Parâmetros: $1 = ID do container
# Retorna: caminho do sqlcmd
# ------------------------------------------------------------------------------
detect_sqlcmd_path() {
    local container_id="$1"
    local container_runtime="podman"

    if ! command -v podman >/dev/null 2>&1; then
        container_runtime="docker"
    fi

    local sqlcmd_path=""

    if $container_runtime exec "$container_id" test -f /opt/mssql-tools/bin/sqlcmd 2>/dev/null; then
        sqlcmd_path="/opt/mssql-tools/bin/sqlcmd"
    elif $container_runtime exec "$container_id" test -f /opt/mssql-tools18/bin/sqlcmd 2>/dev/null; then
        sqlcmd_path="/opt/mssql-tools18/bin/sqlcmd"
    else
        sqlcmd_path=$($container_runtime exec "$container_id" which sqlcmd 2>/dev/null || echo "")
    fi

    if [ -z "$sqlcmd_path" ]; then
        return 1
    fi

    echo "$sqlcmd_path"
}

# ------------------------------------------------------------------------------
# Função: upload_backup_with_progress
# Upload do arquivo de backup para o container com barra de progresso
# Parâmetros: $1 = arquivo de backup, $2 = ID do container
# ------------------------------------------------------------------------------
upload_backup_with_progress() {
    local backup_file="$1"
    local container_id="$2"
    local backup_name=$(basename "$backup_file")
    local container_runtime="podman"

    if ! command -v podman >/dev/null 2>&1; then
        container_runtime="docker"
    fi

    gum style --foreground $COLOR_PRIMARY --bold "Preparando container..."

    # Criar diretório de backup no container
    if ! $container_runtime exec "$container_id" mkdir -p /var/opt/mssql/backup 2>/dev/null; then
        gum style --foreground $COLOR_ERROR "Falha ao criar diretório de backup no container"
        return 1
    fi

    # Remover backup existente se houver
    $container_runtime exec "$container_id" rm -f /var/opt/mssql/backup/"$backup_name" 2>/dev/null || true

    echo ""
    gum style --foreground $COLOR_PRIMARY --bold "Fazendo upload do backup: $backup_name"
    echo ""

    # Upload com barra de progresso usando pv
    pv "$backup_file" | \
        $container_runtime exec -i "$container_id" \
        tee /var/opt/mssql/backup/"$backup_name" > /dev/null

    if [ $? -eq 0 ]; then
        echo ""
        gum style --foreground $COLOR_SUCCESS "Upload completo!"
        return 0
    else
        echo ""
        gum style --foreground $COLOR_ERROR "Falha no upload do backup"
        return 1
    fi
}

# ------------------------------------------------------------------------------
# Função: analyze_backup
# Analisa o backup e extrai informações dos arquivos lógicos
# Parâmetros: $1 = ID container, $2 = nome do backup, $3 = senha SA, $4 = path sqlcmd
# Retorna: PRIMARY_FILE|LOG_FILE
# ------------------------------------------------------------------------------
analyze_backup() {
    local container_id="$1"
    local backup_name="$2"
    local sa_password="$3"
    local sqlcmd_path="$4"
    local container_runtime="podman"

    if ! command -v podman >/dev/null 2>&1; then
        container_runtime="docker"
    fi

    # Criar script temporário para análise
    local temp_script=$(mktemp)
    local temp_output=$(mktemp)

    if [[ "$sqlcmd_path" == *"tools18"* ]]; then
        cat > "$temp_script" <<EOF
#!/bin/bash
$container_runtime exec "$container_id" "$sqlcmd_path" \
    -S localhost -U sa -P "$sa_password" \
    -Q "RESTORE FILELISTONLY FROM DISK = '/var/opt/mssql/backup/$backup_name'" \
    -h -1 -W -C -No
EOF
    else
        cat > "$temp_script" <<EOF
#!/bin/bash
$container_runtime exec "$container_id" "$sqlcmd_path" \
    -S localhost -U sa -P "$sa_password" \
    -Q "RESTORE FILELISTONLY FROM DISK = '/var/opt/mssql/backup/$backup_name'" \
    -h -1 -W
EOF
    fi

    chmod +x "$temp_script"

    # Executar com spinner
    local exit_code=0
    if ! gum spin --spinner line --title "Analisando estrutura do backup..." -- bash -c "$temp_script > $temp_output 2>&1"; then
        exit_code=1
    fi

    local output=$(cat "$temp_output")
    rm -f "$temp_script" "$temp_output"

    if [ $exit_code -ne 0 ]; then
        gum style --foreground $COLOR_ERROR "Falha ao analisar backup:"
        echo "$output"
        return 1
    fi

    # Extrair nomes dos arquivos lógicos
    local primary_file=$(echo "$output" | grep -E '\.(mdf|ndf)' | head -1 | awk '{print $1}')
    local log_file=$(echo "$output" | grep -E '\.ldf' | head -1 | awk '{print $1}')

    if [ -z "$primary_file" ] || [ -z "$log_file" ]; then
        gum style --foreground $COLOR_ERROR "Não foi possível detectar arquivos lógicos do backup"
        return 1
    fi

    echo "$primary_file|$log_file"
}

# ------------------------------------------------------------------------------
# Função: restore_database
# Executa a restauração do banco de dados
# Parâmetros: $1 = container_id, $2 = backup_name, $3 = target_db,
#             $4 = sa_password, $5 = sqlcmd_path, $6 = primary_file, $7 = log_file
# ------------------------------------------------------------------------------
restore_database() {
    local container_id="$1"
    local backup_name="$2"
    local target_db="$3"
    local sa_password="$4"
    local sqlcmd_path="$5"
    local primary_file="$6"
    local log_file="$7"
    local container_runtime="podman"

    if ! command -v podman >/dev/null 2>&1; then
        container_runtime="docker"
    fi

    # Montar query de restauração
    local restore_query="
IF EXISTS (SELECT name FROM sys.databases WHERE name = N'$target_db')
BEGIN
    ALTER DATABASE [$target_db] SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE [$target_db];
END;
RESTORE DATABASE [$target_db] FROM DISK = '/var/opt/mssql/backup/$backup_name'
WITH MOVE '$primary_file' TO '/var/opt/mssql/data/$target_db.mdf',
MOVE '$log_file' TO '/var/opt/mssql/data/${target_db}_log.ldf',
REPLACE, RECOVERY;"

    # Criar script temporário para executar o restore
    local temp_script=$(mktemp)

    if [[ "$sqlcmd_path" == *"tools18"* ]]; then
        cat > "$temp_script" <<EOF
#!/bin/bash
$container_runtime exec "$container_id" "$sqlcmd_path" \
    -S localhost -U sa -P "$sa_password" \
    -Q "$restore_query" \
    -C -No
EOF
    else
        cat > "$temp_script" <<EOF
#!/bin/bash
$container_runtime exec "$container_id" "$sqlcmd_path" \
    -S localhost -U sa -P "$sa_password" \
    -Q "$restore_query"
EOF
    fi

    chmod +x "$temp_script"

    # Executar com spinner visual durante todo o processo
    local result=""
    local exit_code=0

    # Redirecionar output para arquivo temporário
    local temp_output=$(mktemp)

    if gum spin --spinner dot --title "Restaurando banco de dados '$target_db'... (isso pode levar alguns minutos)" -- bash -c "$temp_script > $temp_output 2>&1"; then
        exit_code=0
    else
        exit_code=1
        result=$(cat "$temp_output")
    fi

    # Limpar arquivos temporários
    rm -f "$temp_script" "$temp_output"

    echo ""

    if [ $exit_code -eq 0 ]; then
        return 0
    else
        echo "$result"
        return 1
    fi
}

# ------------------------------------------------------------------------------
# Função: show_summary
# Exibe resumo da operação de restore
# Parâmetros: $1 = success (0 ou 1), $2 = target_db, $3 = backup_file
# ------------------------------------------------------------------------------
show_summary() {
    local success="$1"
    local target_db="$2"
    local backup_file="$3"

    echo ""

    if [ $success -eq 0 ]; then
        gum style \
            --border double \
            --padding "1 2" \
            --border-foreground $COLOR_SUCCESS \
            --foreground $COLOR_SUCCESS \
            --bold \
            "Restore concluído com sucesso!" \
            "" \
            "Banco de dados: $target_db" \
            "Backup: $(basename "$backup_file")" \
            "" \
            "O banco está pronto para uso."
    else
        gum style \
            --border double \
            --padding "1 2" \
            --border-foreground $COLOR_ERROR \
            --foreground $COLOR_ERROR \
            --bold \
            "Falha no restore do banco de dados" \
            "" \
            "Verifique os logs acima para mais detalhes."
    fi
}

# ------------------------------------------------------------------------------
# Função: start_restore_workflow
# Inicia o fluxo completo de restauração
# ------------------------------------------------------------------------------
start_restore_workflow() {
    # Detectar compose.yml
    local compose_file=$(detect_compose_file)

    if [ -z "$compose_file" ]; then
        gum style --foreground $COLOR_ERROR "Arquivo compose.yml não encontrado no diretório atual"
        echo ""

        if gum confirm "Deseja especificar manualmente o caminho do compose.yml?"; then
            compose_file=$(gum input --placeholder="Caminho para compose.yml")
            if [ ! -f "$compose_file" ]; then
                gum style --foreground $COLOR_ERROR "Arquivo não encontrado: $compose_file"
                return 1
            fi
        else
            return 1
        fi
    fi

    gum style --foreground $COLOR_SUCCESS "Compose encontrado: $compose_file"
    echo ""

    # Selecionar container SQL Server
    local service=$(select_container "$compose_file")
    if [ $? -ne 0 ]; then
        return 1
    fi

    gum style --foreground $COLOR_SUCCESS "Container selecionado: $service"
    echo ""

    # Obter ID do container
    gum spin --spinner dot --title "Verificando container em execução..." -- sleep 1
    local container_id=$(get_container_id "$service")

    if [ -z "$container_id" ]; then
        gum style --foreground $COLOR_ERROR "Container '$service' não está em execução"
        echo ""
        gum style "Certifique-se de que o compose está ativo:"
        gum style --foreground $COLOR_PRIMARY "  podman-compose up -d"
        return 1
    fi

    gum style --foreground $COLOR_SUCCESS "Container ativo: $container_id"
    echo ""

    # Ler senha do SA
    local sa_password=$(read_sql_password "$compose_file" "$service")

    if [ -z "$sa_password" ]; then
        gum style --foreground $COLOR_WARNING "Senha SA não encontrada no compose.yml"
        echo ""
        sa_password=$(gum input --password --placeholder="Digite a senha SA manualmente")
        if [ -z "$sa_password" ]; then
            gum style --foreground $COLOR_ERROR "Senha SA é obrigatória"
            return 1
        fi
    else
        gum style --foreground $COLOR_SUCCESS "Credenciais encontradas no compose"
        echo ""
    fi

    # Detectar sqlcmd
    gum spin --spinner dot --title "Detectando sqlcmd no container..." -- sleep 1
    local sqlcmd_path=$(detect_sqlcmd_path "$container_id")

    if [ $? -ne 0 ] || [ -z "$sqlcmd_path" ]; then
        gum style --foreground $COLOR_ERROR "sqlcmd não encontrado no container"
        return 1
    fi

    gum style --foreground $COLOR_SUCCESS "sqlcmd encontrado: $sqlcmd_path"
    echo ""

    # Selecionar backup
    local backup_dir=$(get_config_value "defaults.backup_dir")
    local backup_file=$(select_backup "$backup_dir")

    if [ $? -ne 0 ]; then
        return 1
    fi

    gum style --foreground $COLOR_SUCCESS "Backup selecionado: $(basename "$backup_file")"
    echo ""

    # Nome do banco de destino
    local target_db=$(input_target_db)
    if [ $? -ne 0 ]; then
        return 1
    fi

    echo ""
    gum style --foreground $COLOR_PRIMARY --bold "Resumo da operação:"
    gum style "  Container: $service ($container_id)"
    gum style "  Backup: $(basename "$backup_file")"
    gum style "  Banco de destino: $target_db"
    echo ""

    if ! gum confirm "Deseja prosseguir com o restore?"; then
        gum style --foreground $COLOR_WARNING "Operação cancelada pelo usuário"
        return 1
    fi

    echo ""

    # Upload do backup
    if ! upload_backup_with_progress "$backup_file" "$container_id"; then
        return 1
    fi

    echo ""

    # Analisar backup
    local backup_name=$(basename "$backup_file")
    local files=$(analyze_backup "$container_id" "$backup_name" "$sa_password" "$sqlcmd_path")

    if [ $? -ne 0 ]; then
        return 1
    fi

    local primary_file=$(echo "$files" | cut -d'|' -f1)
    local log_file=$(echo "$files" | cut -d'|' -f2)

    gum style --foreground $COLOR_SUCCESS "Arquivos lógicos detectados:"
    gum style "  Dados: $primary_file"
    gum style "  Log: $log_file"
    echo ""

    # Restaurar banco de dados
    if restore_database "$container_id" "$backup_name" "$target_db" "$sa_password" "$sqlcmd_path" "$primary_file" "$log_file"; then
        show_summary 0 "$target_db" "$backup_file"
        return 0
    else
        show_summary 1 "$target_db" "$backup_file"
        return 1
    fi
}

# ------------------------------------------------------------------------------
# Função: show_main_menu
# Exibe o menu principal da aplicação
# ------------------------------------------------------------------------------
show_main_menu() {
    clear

    gum style \
        --border double \
        --padding "1 2" \
        --border-foreground $COLOR_PRIMARY \
        --align center \
        --bold \
        "SQL Server Backup Restore Tool" \
        "" \
        "Diretório: $(pwd)"

    echo ""

    local choice=$(gum choose \
        --header="O que deseja fazer?" \
        "Restaurar backup" \
        "Sair")

    case $choice in
        "Restaurar backup")
            echo ""
            start_restore_workflow
            echo ""
            read -p "Pressione Enter para continuar..."
            show_main_menu
            ;;
        "Sair")
            gum style --foreground $COLOR_PRIMARY "Até logo!"
            exit 0
            ;;
        *)
            exit 0
            ;;
    esac
}

# ------------------------------------------------------------------------------
# MAIN
# ------------------------------------------------------------------------------
main() {
    check_dependencies
    load_config
    show_main_menu
}

main "$@"

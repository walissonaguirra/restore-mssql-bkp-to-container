## Restaurar Backup do SQL Server em um Contêiner Docker/Podman

[![License](https://img.shields.io/badge/License-GNU%20v3-4EAA25.svg)](LICENSE)
[![Bash](https://img.shields.io/badge/Shell-Bash-4EAA25.svg?style=flat&logo=gnu-bash&logoColor=white)](https://www.gnu.org/software/bash/)


Este repositório contém ferramentas para automatizar a restauração de arquivos de backup (.bak) do SQL Server para bancos de dados em execução dentro de contêineres Docker/Podman.

### Versões Disponíveis

- **TUI (Text User Interface)**: Interface moderna e intuitiva com detecção automática de containers e backups (Recomendado)
- **Script Interativo**: Script bash tradicional com prompts interativos

---

## Versão TUI (Recomendado)

### Características

- Interface TUI moderna e intuitiva usando [gum](https://github.com/charmbracelet/gum)
- Detecção automática de containers SQL Server do `compose.yml`
- Leitura automática de credenciais do compose
- Scan automático de diretório de backups
- Barra de progresso visual durante upload
- Instalação global como comando `restore-mssql`
- Arquivo de configuração YAML
- Suporte para múltiplos projetos salvos

### Dependências

Antes de instalar, certifique-se de ter as seguintes dependências:

#### Arch Linux / Manjaro
```bash
yay -S gum
sudo pacman -S yq pv podman
```

#### Ubuntu / Debian
```bash
# gum
sudo mkdir -p /etc/apt/keyrings
curl -fsSL https://repo.charm.sh/apt/gpg.key | sudo gpg --dearmor -o /etc/apt/keyrings/charm.gpg
echo "deb [signed-by=/etc/apt/keyrings/charm.gpg] https://repo.charm.sh/apt/ * *" | sudo tee /etc/apt/sources.list.d/charm.list
sudo apt update && sudo apt install gum

# Outras dependências
sudo snap install yq
sudo apt install pv podman
```

#### Fedora
```bash
sudo dnf install gum yq pv podman
```

### Instalação

1. Clone o repositório:
```bash
git clone https://github.com/walissonaguirra/restore-mssql-bkp-to-container.git
cd restore-mssql-bkp-to-container
```

2. Torne os scripts executáveis:
```bash
chmod +x install.sh uninstall.sh restore-tui.sh
```

3. Execute o instalador:
```bash
./install.sh
```

O comando `restore-mssql` estará disponível globalmente no seu sistema.

### Como Usar

1. Navegue até o diretório do seu projeto que contém o `compose.yml`:
```bash
cd /caminho/do/seu/projeto
```

2. Execute o comando:
```bash
restore-mssql
```

3. A interface TUI irá:
   - Detectar automaticamente o arquivo `compose.yml`
   - Listar containers SQL Server disponíveis
   - Escanear o diretório de backups (padrão: `./backups`)
   - Permitir seleção visual do backup
   - Solicitar nome do banco de destino
   - Exibir resumo antes de executar
   - Mostrar barra de progresso durante upload
   - Realizar o restore completo

### Configuração

O arquivo de configuração está localizado em `~/.config/restore-mssql/config.yml`:

```yaml
version: "1.0"

defaults:
  # Nome do arquivo compose (procurado no diretório atual)
  compose_file: "compose.yml"

  # Diretório de backups (relativo ao projeto atual)
  backup_dir: "./backups"

  # Container padrão se houver múltiplos
  default_container: ""

# Projetos salvos para acesso rápido (opcional)
projects:
  - name: "Meu Projeto"
    path: "/home/user/meu-projeto"
    compose_file: "docker-compose.yml"
    backup_dir: "/mnt/backups"
    container: "sqlserver"
```

### Estrutura do Projeto

Para usar a TUI, seu projeto deve ter:

```
seu-projeto/
├── compose.yml          # Container SQL Server definido aqui
├── backups/            # Diretório com arquivos .bak
│   ├── database1.bak
│   └── database2.bak
└── ... outros arquivos
```

### Exemplo de compose.yml

```yaml
version: '3.8'

services:
  sqlserver:
    image: mcr.microsoft.com/mssql/server:2022-latest
    environment:
      - ACCEPT_EULA=Y
      - SA_PASSWORD=SuaSenhaForte123!
      - MSSQL_PID=Developer
    ports:
      - "1433:1433"
    volumes:
      - sqldata:/var/opt/mssql

volumes:
  sqldata:
```

### Desinstalação

Para remover o comando do sistema:

```bash
cd restore-mssql-bkp-to-container
./uninstall.sh
```

---

## Versão Script Interativo (restore.sh)

### Descrição

O script `restore.sh` foi projetado para simplificar o processo de restauração de bancos de dados SQL Server, especialmente em ambientes de desenvolvimento. Ele interage com um contêiner Docker existente, copia o arquivo de backup para dentro dele e executa os comandos `sqlcmd` necessários para restaurar o banco de dados.

O script realiza as seguintes ações:
1.  Solicita interativamente o ID do contêiner, o caminho do arquivo de backup, o nome do banco de dados de destino e a senha do usuário 'sa'.
2.  Cria um diretório de backup dentro do contêiner.
3.  Copia o arquivo de backup do host para o contêiner.
4.  Detecta automaticamente os nomes lógicos dos arquivos de dados (.mdf) e de log (.ldf) do backup.
5.  Permite que o usuário confirme ou altere os nomes lógicos detectados.
6.  Executa a restauração, substituindo o banco de dados de destino se ele já existir.

### Requisitos

- Docker instalado e em execução na máquina host.
- Um contêiner Docker com uma instância do SQL Server em execução.
- As ferramentas de linha de comando do SQL Server (`sqlcmd`) devem estar instaladas dentro do contêiner.

### Como Usar

Para uma execução rápida sem clonar o repositório, você pode usar o comando abaixo. O script será baixado e executado diretamente.

```sh
bash <(curl -sSL 'https://raw.githubusercontent.com/walissonaguirra/restore-mssql-bkp-to-container/main/restore.sh')
```

Após iniciar o script por qualquer um dos métodos, siga as instruções no terminal para fornecer as informações necessárias (ID do contêiner, caminho do backup, etc.).

|Terminal|
|---|
|<img src ="https://github.com/user-attachments/assets/6bbbfc0c-b4cd-4423-bcc4-45540077d18e" />|

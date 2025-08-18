## Restaurar Backup do SQL Server em um Contêiner Docker

[![License](https://img.shields.io/badge/License-GNU%20v3-4EAA25.svg)](LICENSE)
[![Bash](https://img.shields.io/badge/Shell-Bash-4EAA25.svg?style=flat&logo=gnu-bash&logoColor=white)](https://www.gnu.org/software/bash/)


Este repositório contém um script de shell para automatizar a restauração de um arquivo de backup (.bak) do SQL Server para um banco de dados em execução dentro de um contêiner Docker.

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

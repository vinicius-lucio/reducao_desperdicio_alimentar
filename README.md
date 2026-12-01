# 🍃 Sistema de Redução de Desperdício Alimentar

## 📌 Sobre o projeto

Este projeto foi desenvolvido como parte da atividade A3 da disciplina de Banco de Dados. Seu objetivo é desenvolver uma estrutura de banco de dados capaz de auxiliar no gerenciamento de excedentes alimentares, conectando estabelecimentos doadores a instituições e pessoas que necessitam de alimentos.

A solução busca contribuir para a redução do desperdício alimentar, permitindo o cadastro de alimentos excedentes, o gerenciamento de doações e o acompanhamento dos impactos ambientais positivos gerados.

## 🎯 Objetivos

- Gerenciar usuários doadores e receptores.
- Cadastrar alimentos excedentes e suas respectivas validades.
- Registrar e controlar doações de alimentos.
- Evitar doações acima da quantidade disponível.
- Associar receitas aos alimentos cadastrados.
- Monitorar a quantidade de alimentos reaproveitados.
- Estimar a quantidade de CO₂ que deixou de ser emitida.
- Gerar relatórios para análise dos resultados.

## 🛠️ Tecnologias utilizadas

- **SGBD:** MySQL 8.0.16+
- **Ferramenta de gerenciamento:** MySQL Workbench
- **Linguagem:** SQL

## 🗄️ Estrutura do banco de dados

O banco de dados `desperdicio_alimentar` é composto por seis tabelas principais:

| Tabela | Descrição |
|---|---|
| `usuario` | Armazena os dados dos usuários e seus perfis. |
| `alimento_excedente` | Registra os alimentos disponíveis para doação. |
| `doacao` | Armazena os registros de doações realizadas. |
| `receita` | Armazena receitas que aproveitam alimentos. |
| `receita_alimento` | Realiza o relacionamento entre receitas e alimentos. |
| `metrica_impacto` | Armazena indicadores de impacto ambiental e alimentar. |

### Relacionamentos

- Um usuário pode cadastrar diversos alimentos excedentes.
- Um alimento pode estar relacionado a diferentes doações.
- Um usuário pode receber diversas doações.
- Uma receita pode estar associada a diversos alimentos.
- Um usuário pode possuir métricas de impacto em diferentes meses.

## ⚙️ Recursos implementados

O projeto utiliza recursos do MySQL para garantir integridade, automatização e organização dos dados.

### Constraints
- PRIMARY KEY
- FOREIGN KEY
- UNIQUE
- NOT NULL
- CHECK
- DEFAULT

### Índices

Foram criados índices para otimizar consultas relacionadas a doadores, status dos alimentos, validade, receptores, datas de retirada e ingredientes.

### Views

| View | Funcionalidade |
|---|---|
| `vw_excedentes_disponiveis` | Exibe alimentos disponíveis para doação e seus respectivos doadores. |
| `vw_doacoes_detalhadas` | Apresenta informações completas sobre as doações. |
| `vw_impacto_mensal` | Consolida os indicadores mensais de impacto. |

### Triggers

| Trigger | Funcionalidade |
|---|---|
| `trg_valida_alimento_insert` | Impede o cadastro de alimentos com validade anterior à data atual. |
| `trg_valida_alimento_update` | Valida a atualização da validade e do status dos alimentos. |
| `trg_valida_doacao` | Valida as regras de negócio antes de registrar uma doação. |
| `trg_apos_doacao` | Atualiza automaticamente o status do alimento e as métricas de impacto após uma doação. |

### Stored Procedures

- `sp_registrar_doacao`: registra uma doação utilizando transação e bloqueio da linha do alimento para reduzir problemas de concorrência.
- `sp_expirar_vencidos`: atualiza automaticamente o status dos alimentos cuja validade expirou.

### Função

- `fn_co2_evitado`: calcula uma estimativa de CO₂ evitado com base na quantidade de alimentos reaproveitados.

O cálculo utiliza um fator ilustrativo de 2,5 kg de CO₂ equivalente por kg de alimento.

## 📊 Consultas para relatórios

O projeto disponibiliza consultas para:

1. Acompanhamento do impacto ambiental mensal.
2. Ranking dos usuários doadores por quantidade de alimentos doados.
3. Identificação de alimentos próximos do vencimento.
4. Cálculo da taxa de aproveitamento por categoria.
5. Consulta de receitas associadas aos alimentos disponíveis ou reservados.

## 🚀 Como executar o projeto

### Pré-requisitos

- MySQL Server 8.0.16 ou superior.
- MySQL Workbench.
- Permissão para criar bancos de dados, tabelas, funções, procedures, triggers e roles.

### 1. Baixar o projeto

Clone o repositório:

```bash
git clone URL_DO_REPOSITORIO
```

Ou baixe os arquivos diretamente pelo GitHub.

### 2. Abrir o MySQL Workbench

- Inicie o MySQL Workbench.
- Conecte-se à sua instância MySQL.
- Abra uma nova aba de consulta SQL.

### 3. Executar o script

- Abra o arquivo `banco_desperdicio_alimentar.sql`.
- Execute o script completo utilizando o botão de execução (raio).
- Aguarde a criação do banco, das tabelas, constraints, índices, funções, triggers, procedures, views e inserção dos dados de teste.

**Atenção:** o script contém `DROP DATABASE IF EXISTS`, portanto, caso o banco `desperdicio_alimentar` já exista, ele será excluído e recriado. Os dados anteriores serão perdidos.

### 4. Verificar a criação

Após a execução, utilize:

```sql
USE desperdicio_alimentar;

SHOW TABLES;
```

Para verificar as views:

```sql
SHOW FULL TABLES WHERE TABLE_TYPE = 'VIEW';
```

Para verificar as procedures:

```sql
SHOW PROCEDURE STATUS
WHERE Db = 'desperdicio_alimentar';
```

Para verificar os dados cadastrados:

```sql
SELECT * FROM usuario;
SELECT * FROM alimento_excedente;
SELECT * FROM doacao;
SELECT * FROM metrica_impacto;
```

## 🧪 Exemplos de utilização

Registrar uma nova doação:

```sql
CALL sp_registrar_doacao(2, 5, CURRENT_DATE(), 5.00);
```

Consultar alimentos disponíveis:

```sql
SELECT * FROM vw_excedentes_disponiveis;
```

Consultar doações detalhadas:

```sql
SELECT * FROM vw_doacoes_detalhadas;
```

Consultar o impacto mensal:

```sql
SELECT * FROM vw_impacto_mensal;
```

Atualizar alimentos vencidos:

```sql
CALL sp_expirar_vencidos();
```

## 🔐 Controle de permissões

O projeto contempla quatro roles do MySQL:

- `role_admin`: acesso administrativo ao banco.
- `role_doador`: permissões relacionadas ao cadastro e consulta de informações de doação.
- `role_receptor`: acesso aos excedentes disponíveis e execução da procedure de registro de doação.
- `role_analista`: acesso às métricas e indicadores de impacto.

As roles precisam ser atribuídas aos usuários MySQL correspondentes. O isolamento dos registros por usuário deve ser complementado pela aplicação, pois o MySQL não oferece Row Level Security nativo equivalente ao PostgreSQL.

## 🌱 Impacto esperado

A estrutura desenvolvida busca incentivar o reaproveitamento de alimentos que seriam descartados, facilitando a comunicação entre doadores e receptores.

Por meio do registro das doações e das métricas de impacto, o sistema permite acompanhar a quantidade de alimentos reaproveitados e estimar os benefícios ambientais gerados.

## 👨‍💻 Projeto acadêmico

Projeto desenvolvido para a atividade A3 da disciplina de Banco de Dados.

**Tema:** Redução de Desperdício Alimentar.

**SGBD:** MySQL 8.0.16+.

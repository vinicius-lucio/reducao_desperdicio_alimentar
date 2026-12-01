-- =====================================================================
-- PROJETO A3 - BANCO DE DADOS | REDUCAO DE DESPERDICIO ALIMENTAR
-- SGBD: MySQL 8.0.16+
-- Compatibilidade: MySQL Workbench
--
-- IMPORTANTE:
-- 1. Execute o arquivo inteiro em uma conexao MySQL com permissao para
--    criar bancos, tabelas, rotinas, triggers e roles.
-- 2. Este script recria o banco do zero (DROP DATABASE).
-- 3. O MySQL nao possui Row Level Security nativo equivalente ao
--    PostgreSQL. O controle por usuario deve ser aplicado pela aplicacao.
-- =====================================================================

-- ===== 01. BANCO DE DADOS =====
DROP DATABASE IF EXISTS desperdicio_alimentar;

CREATE DATABASE desperdicio_alimentar
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;

USE desperdicio_alimentar;

-- ===== 02. TABELAS =====

CREATE TABLE usuario (
    id_usuario INT AUTO_INCREMENT PRIMARY KEY,
    nome VARCHAR(150) NOT NULL,
    tipo_perfil ENUM('Restaurante', 'Supermercado', 'Instituicao', 'Residencia') NOT NULL,
    documento VARCHAR(18) NOT NULL,
    endereco VARCHAR(255) NOT NULL,
    telefone VARCHAR(20),
    CONSTRAINT uq_usuario_documento UNIQUE (documento)
) ENGINE = InnoDB;

CREATE TABLE alimento_excedente (
    id_alimento INT AUTO_INCREMENT PRIMARY KEY,
    id_usuario_doador INT NOT NULL,
    nome_item VARCHAR(120) NOT NULL,
    categoria ENUM('Hortifruti', 'Padaria', 'Graos', 'Laticinios') NOT NULL,
    quantidade_kg DECIMAL(10,2) NOT NULL,
    data_validade DATE NOT NULL,
    status_item ENUM('Disponivel', 'Reservado', 'Doado', 'Vencido')
        NOT NULL DEFAULT 'Disponivel',

    CONSTRAINT chk_alimento_quantidade CHECK (quantidade_kg > 0),
    CONSTRAINT fk_alimento_doador
        FOREIGN KEY (id_usuario_doador)
        REFERENCES usuario (id_usuario)
        ON DELETE RESTRICT ON UPDATE CASCADE,

    INDEX idx_alimento_doador (id_usuario_doador),
    INDEX idx_alimento_status_validade (status_item, data_validade)
) ENGINE = InnoDB;

CREATE TABLE doacao (
    id_doacao INT AUTO_INCREMENT PRIMARY KEY,
    id_alimento INT NOT NULL,
    id_usuario_receptor INT NOT NULL,
    data_retirada DATE NOT NULL,
    quantidade_doada_kg DECIMAL(10,2) NOT NULL,

    CONSTRAINT chk_doacao_quantidade CHECK (quantidade_doada_kg > 0),
    CONSTRAINT fk_doacao_alimento
        FOREIGN KEY (id_alimento)
        REFERENCES alimento_excedente (id_alimento)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_doacao_receptor
        FOREIGN KEY (id_usuario_receptor)
        REFERENCES usuario (id_usuario)
        ON DELETE RESTRICT ON UPDATE CASCADE,

    INDEX idx_doacao_alimento (id_alimento),
    INDEX idx_doacao_receptor (id_usuario_receptor),
    INDEX idx_doacao_data (data_retirada)
) ENGINE = InnoDB;

CREATE TABLE receita (
    id_receita INT AUTO_INCREMENT PRIMARY KEY,
    titulo VARCHAR(150) NOT NULL,
    ingrediente_principal VARCHAR(100) NOT NULL,
    modo_preparo TEXT NOT NULL,
    tempo_preparo_min INT NOT NULL,
    CONSTRAINT chk_receita_tempo CHECK (tempo_preparo_min > 0),
    INDEX idx_receita_ingrediente (ingrediente_principal)
) ENGINE = InnoDB;

-- Relacionamento N:N entre receita e alimento excedente.
CREATE TABLE receita_alimento (
    id_receita INT NOT NULL,
    id_alimento INT NOT NULL,

    PRIMARY KEY (id_receita, id_alimento),

    CONSTRAINT fk_receita_alimento_receita
        FOREIGN KEY (id_receita)
        REFERENCES receita (id_receita)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_receita_alimento_alimento
        FOREIGN KEY (id_alimento)
        REFERENCES alimento_excedente (id_alimento)
        ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE = InnoDB;

CREATE TABLE metrica_impacto (
    id_metrica INT AUTO_INCREMENT PRIMARY KEY,
    id_usuario INT NOT NULL,
    mes_referencia CHAR(7) NOT NULL,
    total_kg_salvos DECIMAL(12,2) NOT NULL DEFAULT 0,
    co2_evitado_kg DECIMAL(12,2) NOT NULL DEFAULT 0,

    CONSTRAINT chk_metrica_mes
        CHECK (mes_referencia REGEXP '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    CONSTRAINT chk_metrica_kg CHECK (total_kg_salvos >= 0),
    CONSTRAINT chk_metrica_co2 CHECK (co2_evitado_kg >= 0),
    CONSTRAINT uq_metrica_usuario_mes UNIQUE (id_usuario, mes_referencia),
    CONSTRAINT fk_metrica_usuario
        FOREIGN KEY (id_usuario)
        REFERENCES usuario (id_usuario)
        ON DELETE RESTRICT ON UPDATE CASCADE,

    INDEX idx_metrica_mes (mes_referencia)
) ENGINE = InnoDB;

-- ===== 03. FUNCAO =====
-- Fator ilustrativo: 2,5 kg CO2e por kg de alimento.
-- Substituir por fator de fonte oficial antes de divulgar resultados.

DELIMITER $$

CREATE FUNCTION fn_co2_evitado(p_kg DECIMAL(12,2))
RETURNS DECIMAL(12,2)
DETERMINISTIC
NO SQL
BEGIN
    RETURN ROUND(p_kg * 2.5, 2);
END$$

-- ===== 04. TRIGGERS =====

-- Impede cadastrar alimento com validade anterior a hoje.
CREATE TRIGGER trg_valida_alimento_insert
BEFORE INSERT ON alimento_excedente
FOR EACH ROW
BEGIN
    IF NEW.data_validade < CURRENT_DATE() THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Nao e permitido cadastrar alimento vencido.';
    END IF;
END$$

-- Tambem valida a data quando um alimento existente e atualizado.
CREATE TRIGGER trg_valida_alimento_update
BEFORE UPDATE ON alimento_excedente
FOR EACH ROW
BEGIN
    IF NEW.data_validade < CURRENT_DATE()
       AND NEW.status_item <> 'Vencido' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Alimento com validade vencida deve ter status Vencido.';
    END IF;
END$$

-- Valida a doacao antes de inserir.
CREATE TRIGGER trg_valida_doacao
BEFORE INSERT ON doacao
FOR EACH ROW
BEGIN
    DECLARE v_doador INT DEFAULT NULL;
    DECLARE v_quantidade DECIMAL(10,2) DEFAULT 0;
    DECLARE v_validade DATE DEFAULT NULL;
    DECLARE v_status VARCHAR(12) DEFAULT NULL;
    DECLARE v_ja_doado DECIMAL(12,2) DEFAULT 0;

    SELECT id_usuario_doador, quantidade_kg, data_validade, status_item
      INTO v_doador, v_quantidade, v_validade, v_status
      FROM alimento_excedente
     WHERE id_alimento = NEW.id_alimento;

    IF v_doador IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Alimento informado nao existe.';
    END IF;

    IF v_status IN ('Doado', 'Vencido') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Alimento nao esta disponivel para doacao.';
    END IF;

    IF NEW.id_usuario_receptor = v_doador THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Doador e receptor nao podem ser o mesmo usuario.';
    END IF;

    IF NEW.data_retirada > v_validade THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Data de retirada posterior a validade do alimento.';
    END IF;

    IF NEW.quantidade_doada_kg <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A quantidade doada deve ser maior que zero.';
    END IF;

    SELECT COALESCE(SUM(quantidade_doada_kg), 0)
      INTO v_ja_doado
      FROM doacao
     WHERE id_alimento = NEW.id_alimento;

    IF v_ja_doado + NEW.quantidade_doada_kg > v_quantidade THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Quantidade doada excede o total cadastrado.';
    END IF;
END$$

-- Atualiza status e metricas depois de uma doacao.
CREATE TRIGGER trg_apos_doacao
AFTER INSERT ON doacao
FOR EACH ROW
BEGIN
    DECLARE v_doador INT;
    DECLARE v_quantidade DECIMAL(10,2);
    DECLARE v_total_doado DECIMAL(12,2);

    SELECT id_usuario_doador, quantidade_kg
      INTO v_doador, v_quantidade
      FROM alimento_excedente
     WHERE id_alimento = NEW.id_alimento;

    SELECT COALESCE(SUM(quantidade_doada_kg), 0)
      INTO v_total_doado
      FROM doacao
     WHERE id_alimento = NEW.id_alimento;

    UPDATE alimento_excedente
       SET status_item = CASE
           WHEN v_total_doado >= v_quantidade THEN 'Doado'
           ELSE 'Reservado'
       END
     WHERE id_alimento = NEW.id_alimento;

    INSERT INTO metrica_impacto (
        id_usuario,
        mes_referencia,
        total_kg_salvos,
        co2_evitado_kg
    )
    VALUES (
        v_doador,
        DATE_FORMAT(NEW.data_retirada, '%Y-%m'),
        NEW.quantidade_doada_kg,
        fn_co2_evitado(NEW.quantidade_doada_kg)
    )
    ON DUPLICATE KEY UPDATE
        total_kg_salvos = total_kg_salvos + NEW.quantidade_doada_kg,
        co2_evitado_kg = co2_evitado_kg + fn_co2_evitado(NEW.quantidade_doada_kg);
END$$

-- ===== 05. STORED PROCEDURES =====

-- Registra doacao com bloqueio da linha do alimento.
-- O bloqueio reduz o risco de duas doacoes simultaneas excederem o estoque.
CREATE PROCEDURE sp_registrar_doacao(
    IN p_id_alimento INT,
    IN p_id_receptor INT,
    IN p_data_retirada DATE,
    IN p_qtd DECIMAL(10,2)
)
BEGIN
    DECLARE v_id_encontrado INT DEFAULT NULL;

    DECLARE CONTINUE HANDLER FOR NOT FOUND
        SET v_id_encontrado = NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    -- Bloqueia a linha do alimento ate o fim da transacao.
    SELECT id_alimento
      INTO v_id_encontrado
      FROM alimento_excedente
     WHERE id_alimento = p_id_alimento
     FOR UPDATE;

    IF v_id_encontrado IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Alimento informado nao existe.';
    END IF;

    IF p_qtd IS NULL OR p_qtd <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Quantidade da doacao deve ser maior que zero.';
    END IF;

    INSERT INTO doacao (
        id_alimento,
        id_usuario_receptor,
        data_retirada,
        quantidade_doada_kg
    )
    VALUES (
        p_id_alimento,
        p_id_receptor,
        p_data_retirada,
        p_qtd
    );

    COMMIT;
END$$

-- Marca como vencidos os alimentos cuja validade ja passou.
CREATE PROCEDURE sp_expirar_vencidos()
BEGIN
    UPDATE alimento_excedente
       SET status_item = 'Vencido'
     WHERE status_item IN ('Disponivel', 'Reservado')
       AND data_validade < CURRENT_DATE();
END$$

DELIMITER ;

-- ===== 06. VIEWS =====

CREATE VIEW vw_excedentes_disponiveis AS
SELECT
    a.id_alimento,
    a.nome_item,
    a.categoria,
    a.quantidade_kg,
    a.data_validade,
    DATEDIFF(a.data_validade, CURRENT_DATE()) AS dias_para_vencer,
    u.nome AS doador,
    u.endereco,
    u.telefone
FROM alimento_excedente AS a
INNER JOIN usuario AS u
    ON u.id_usuario = a.id_usuario_doador
WHERE a.status_item = 'Disponivel'
  AND a.data_validade >= CURRENT_DATE();

CREATE VIEW vw_doacoes_detalhadas AS
SELECT
    d.id_doacao,
    d.data_retirada,
    d.quantidade_doada_kg,
    a.nome_item,
    a.categoria,
    ud.nome AS doador,
    ur.nome AS receptor
FROM doacao AS d
INNER JOIN alimento_excedente AS a
    ON a.id_alimento = d.id_alimento
INNER JOIN usuario AS ud
    ON ud.id_usuario = a.id_usuario_doador
INNER JOIN usuario AS ur
    ON ur.id_usuario = d.id_usuario_receptor;

CREATE VIEW vw_impacto_mensal AS
SELECT
    mes_referencia,
    SUM(total_kg_salvos) AS kg_salvos,
    SUM(co2_evitado_kg) AS co2_evitado_kg
FROM metrica_impacto
GROUP BY mes_referencia;

-- ===== 07. DADOS DE TESTE =====

INSERT INTO usuario (nome, tipo_perfil, documento, endereco, telefone) VALUES
('Restaurante Sabor da Terra', 'Restaurante', '11.111.111/0001-11', 'Rua das Flores, 100 - Osasco/SP', '(11) 4000-0001'),
('Supermercado Bom Preco', 'Supermercado', '22.222.222/0001-22', 'Av. Central, 500 - Osasco/SP', '(11) 4000-0002'),
('Padaria Pao Quente', 'Restaurante', '33.333.333/0001-33', 'Rua do Trigo, 45 - Barueri/SP', '(11) 4000-0003'),
('ONG Mesa Cheia', 'Instituicao', '44.444.444/0001-44', 'Rua da Esperanca, 80 - Osasco/SP', '(11) 4000-0004'),
('Abrigo Casa Aberta', 'Instituicao', '55.555.555/0001-55', 'Rua da Paz, 12 - Carapicuiba/SP', '(11) 4000-0005');

INSERT INTO alimento_excedente
(id_usuario_doador, nome_item, categoria, quantidade_kg, data_validade) VALUES
(1, 'Arroz cozido', 'Graos', 20.00, DATE_ADD(CURRENT_DATE(), INTERVAL 1 DAY)),
(1, 'Cenoura', 'Hortifruti', 15.50, DATE_ADD(CURRENT_DATE(), INTERVAL 3 DAY)),
(2, 'Iogurte natural', 'Laticinios', 12.00, DATE_ADD(CURRENT_DATE(), INTERVAL 2 DAY)),
(2, 'Banana madura', 'Hortifruti', 30.00, DATE_ADD(CURRENT_DATE(), INTERVAL 2 DAY)),
(3, 'Pao frances', 'Padaria', 10.00, DATE_ADD(CURRENT_DATE(), INTERVAL 1 DAY)),
(3, 'Pao de forma', 'Padaria', 8.00, DATE_ADD(CURRENT_DATE(), INTERVAL 4 DAY));

INSERT INTO receita (titulo, ingrediente_principal, modo_preparo, tempo_preparo_min) VALUES
('Bolo de banana madura', 'Banana', 'Amasse as bananas, misture aos demais ingredientes e asse.', 45),
('Rabanada de pao amanhecido', 'Pao', 'Molhe o pao no leite, passe no ovo e frite.', 30);

INSERT INTO receita_alimento (id_receita, id_alimento) VALUES
(1, 4),
(2, 5),
(2, 6);

-- Registra doacoes de exemplo.
-- A procedure inicia e finaliza uma transacao para cada chamada.
CALL sp_registrar_doacao(1, 4, CURRENT_DATE(), 20.00);
CALL sp_registrar_doacao(5, 5, CURRENT_DATE(), 10.00);
CALL sp_registrar_doacao(4, 4, DATE_ADD(CURRENT_DATE(), INTERVAL 1 DAY), 18.00);

-- ===== 08. CONSULTAS PARA RELATORIOS =====

-- 8.1 Impacto mensal: quilos salvos e CO2 evitado.
SELECT *
FROM vw_impacto_mensal
ORDER BY mes_referencia;

-- 8.2 Ranking dos doadores por quilos doados.
SELECT
    u.nome,
    SUM(d.quantidade_doada_kg) AS kg_doados
FROM doacao AS d
INNER JOIN alimento_excedente AS a
    ON a.id_alimento = d.id_alimento
INNER JOIN usuario AS u
    ON u.id_usuario = a.id_usuario_doador
GROUP BY u.id_usuario, u.nome
ORDER BY kg_doados DESC
LIMIT 5;

-- 8.3 Itens disponiveis que vencem em ate 3 dias.
SELECT
    nome_item,
    quantidade_kg,
    data_validade,
    doador,
    dias_para_vencer
FROM vw_excedentes_disponiveis
WHERE dias_para_vencer <= 3
ORDER BY data_validade;

-- 8.4 Taxa de aproveitamento por categoria.
SELECT
    a.categoria,
    SUM(a.quantidade_kg) AS kg_cadastrados,
    COALESCE(SUM(d.kg_doados), 0) AS kg_doados,
    ROUND(
        100 * COALESCE(SUM(d.kg_doados), 0) / NULLIF(SUM(a.quantidade_kg), 0),
        1
    ) AS pct_aproveitado
FROM alimento_excedente AS a
LEFT JOIN (
    SELECT
        id_alimento,
        SUM(quantidade_doada_kg) AS kg_doados
    FROM doacao
    GROUP BY id_alimento
) AS d
    ON d.id_alimento = a.id_alimento
GROUP BY a.categoria
ORDER BY pct_aproveitado DESC;

-- 8.5 Receitas associadas a alimentos ainda disponiveis ou reservados.
SELECT
    r.titulo,
    a.nome_item,
    a.data_validade,
    a.status_item
FROM receita AS r
INNER JOIN receita_alimento AS ra
    ON ra.id_receita = r.id_receita
INNER JOIN alimento_excedente AS a
    ON a.id_alimento = ra.id_alimento
WHERE a.status_item IN ('Disponivel', 'Reservado')
ORDER BY a.data_validade;

-- ===== 09. EXEMPLOS DE OPERACAO =====
-- Descomente para executar quando desejar:
-- CALL sp_expirar_vencidos();
-- SELECT * FROM vw_excedentes_disponiveis;
-- SELECT * FROM vw_doacoes_detalhadas;
-- SELECT * FROM metrica_impacto;

-- ===== 10. PERMISSOES (OPCIONAL) =====
-- O bloco abaixo cria roles do MySQL 8.0. Execute com usuario administrador.
-- As roles nao implementam isolamento por linha: a aplicacao deve filtrar
-- os registros de cada doador pelo id_usuario autenticado.

CREATE ROLE IF NOT EXISTS 'role_admin';
CREATE ROLE IF NOT EXISTS 'role_doador';
CREATE ROLE IF NOT EXISTS 'role_receptor';
CREATE ROLE IF NOT EXISTS 'role_analista';

GRANT ALL PRIVILEGES ON desperdicio_alimentar.* TO 'role_admin';

GRANT SELECT, INSERT, UPDATE
ON desperdicio_alimentar.alimento_excedente TO 'role_doador';
GRANT SELECT
ON desperdicio_alimentar.vw_doacoes_detalhadas TO 'role_doador';
GRANT SELECT
ON desperdicio_alimentar.receita TO 'role_doador';
GRANT SELECT
ON desperdicio_alimentar.receita_alimento TO 'role_doador';

GRANT SELECT
ON desperdicio_alimentar.vw_excedentes_disponiveis TO 'role_receptor';
GRANT SELECT
ON desperdicio_alimentar.receita TO 'role_receptor';
GRANT SELECT
ON desperdicio_alimentar.receita_alimento TO 'role_receptor';
GRANT EXECUTE
ON PROCEDURE desperdicio_alimentar.sp_registrar_doacao TO 'role_receptor';

GRANT SELECT
ON desperdicio_alimentar.vw_impacto_mensal TO 'role_analista';
GRANT SELECT
ON desperdicio_alimentar.metrica_impacto TO 'role_analista';

-- Para atribuir uma role a um usuario MySQL ja existente, use:
-- GRANT 'role_admin' TO 'seu_usuario'@'localhost';
-- SET DEFAULT ROLE 'role_admin' TO 'seu_usuario'@'localhost';

-- =====================================================================
-- FIM DO SCRIPT
-- =====================================================================

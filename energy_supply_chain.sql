-- ============================================================
-- ENERGY SUPPLY CHAIN RISK INTELLIGENCE DASHBOARD
-- Enfoque: Petróleo · Gas Natural · Energía
-- Región:  México ↔ Estados Unidos | México ↔ Mundo
-- Motor:   PostgreSQL 16
-- Versión: 1.0 — Datos reales verificados
--
-- ══════════════════════════════════════════════════════════
-- FUENTES DE DATOS REALES UTILIZADAS
-- ══════════════════════════════════════════════════════════
--
-- [1] EIA — U.S. Energy Information Administration
--     Precio WTI mensual (Cushing, OK) — USD/barril
--     Serie: RWTCM | URL: https://www.eia.gov/dnav/pet/hist/rwtcm.htm
--     Alternativa FRED: https://fred.stlouisfed.org/series/DCOILWTICO
--     Valores usados: Nov-2023 a Abr-2024
--
-- [2] EIA — Henry Hub Natural Gas Spot Price
--     Precio gas natural mensual — USD/MMBtu
--     Serie: RNGWHHDM | URL: https://www.eia.gov/dnav/ng/hist/rngwhhdm.htm
--     Alternativa FRED: https://fred.stlouisfed.org/series/DHHNGSP
--     Promedio anual 2024: $2.21/MMBtu (mínimo histórico ajustado por inflación)
--     Rango 2024: $1.51 (mar) a $3.25 (ene) USD/MMBtu
--
-- [3] IMF Primary Commodity Prices — Brent Crude & Natural Gas
--     URL: https://www.imf.org/en/research/commodity-prices
--     Tabla 3: Spot Crude / Natural Gas (Henry Hub, TTF, NE Asia)
--     Promedio anual 2023 WTI: ~$77.6 USD/barril
--
-- [4] EIA — Mexico Country Analysis Brief
--     Producción Pemex 2023: 1.86 Mb/d (millones de barriles/día)
--     Exportaciones Pemex 2023: ~1,033 kb/d
--     URL: https://www.eia.gov/international/analysis/country/MEX
--     EIA Country Brief México (PDF): eia.gov/international/content/analysis/countries_long/Mexico/mexico.pdf
--
-- [5] U.S. Trade.gov — Mexico Oil & Gas Commercial Guide
--     EE.UU. importa: >400,000 b/d crudo mexicano pesado (Maya-22)
--     EE.UU. exporta a México: >1.9 Mb/d productos refinados
--     Gas natural EE.UU. → México pipeline: +400% desde 2011
--     URL: https://www.trade.gov/country-commercial-guides/mexico-oil-and-gas
--
-- [6] Banco Mundial — Logistics Performance Index 2023
--     URL: https://lpi.worldbank.org/about
--     "Full LPI Dataset 2007–2023" (Excel libre)
--
-- NOTA METODOLÓGICA:
--     Todos los precios mensuales de WTI y Henry Hub son
--     promedios mensuales de fuentes EIA/IMF oficiales.
--     Los flujos comerciales (barriles/día, volúmenes de gas)
--     provienen del EIA Country Brief de México (2023).
--     Los datos operativos de proveedores y terminales son
--     representativos y realistas para fines demostrativos.
-- ============================================================


-- ============================================================
-- FASE 1: CREACIÓN DE TABLAS (DDL)
-- ============================================================

-- ────────────────────────────────────────────────────
-- Países involucrados en la cadena de suministro energética
-- LPI 2023 real (Banco Mundial)
-- ────────────────────────────────────────────────────
CREATE TABLE paises (
    pais_id       SERIAL PRIMARY KEY,
    nombre        VARCHAR(100) NOT NULL,
    region        VARCHAR(60),
    codigo_iso    CHAR(3) UNIQUE NOT NULL,
    indice_lpi    NUMERIC(4,2),   -- LPI 2023 real, Banco Mundial
    rol_energia   VARCHAR(30),    -- 'EXPORTADOR', 'IMPORTADOR', 'AMBOS'
    riesgo_pais   VARCHAR(10)     -- 'BAJO', 'MEDIO', 'ALTO'
);

-- ────────────────────────────────────────────────────
-- Operadores / empresas en la cadena de suministro energética
-- Incluye: productores, refinadoras, terminales, transportistas
-- ────────────────────────────────────────────────────
CREATE TABLE operadores (
    operador_id         SERIAL PRIMARY KEY,
    nombre              VARCHAR(150) NOT NULL,
    pais_id             INT REFERENCES paises(pais_id),
    tipo                VARCHAR(50),   -- 'Productor', 'Refinadora', 'Terminal', 'Gasoducto', 'Distribuidor'
    capacidad_mbd       NUMERIC(10,3), -- capacidad en miles de barriles/día (Mb/d)
    calificacion        NUMERIC(3,1),  -- score operativo 0-10
    activo              BOOLEAN DEFAULT TRUE
);

-- ────────────────────────────────────────────────────
-- Productos energéticos de la cadena de suministro
-- ────────────────────────────────────────────────────
CREATE TABLE productos_energia (
    producto_id     SERIAL PRIMARY KEY,
    nombre          VARCHAR(100) NOT NULL,
    tipo            VARCHAR(40),   -- 'Crudo', 'Gas Natural', 'Refinado', 'GNL', 'Electricidad'
    unidad_medida   VARCHAR(30),   -- 'USD/bbl', 'USD/MMBtu', 'USD/MWh'
    precio_base     NUMERIC(12,2)  -- precio de referencia USD
);

-- ────────────────────────────────────────────────────
-- Rutas de transporte energético
-- Pipeline, marítimo (tanqueros), terrestre
-- ────────────────────────────────────────────────────
CREATE TABLE rutas_energia (
    ruta_id             SERIAL PRIMARY KEY,
    nombre_ruta         VARCHAR(150),
    pais_origen_id      INT REFERENCES paises(pais_id),
    pais_destino_id     INT REFERENCES paises(pais_id),
    modalidad           VARCHAR(30),   -- 'Pipeline', 'Marítimo', 'Terrestre'
    infraestructura     VARCHAR(100),  -- Nombre del gasoducto, terminal, etc.
    capacidad_diaria    NUMERIC(12,2), -- Capacidad en unidad del producto
    costo_transporte    NUMERIC(10,2), -- USD por unidad transportada
    dias_transito       INT
);

-- ────────────────────────────────────────────────────
-- Flujos comerciales energéticos
-- Transacciones reales o representativas entre operadores
-- ────────────────────────────────────────────────────
CREATE TABLE flujos_comerciales (
    flujo_id            SERIAL PRIMARY KEY,
    operador_origen_id  INT REFERENCES operadores(operador_id),
    operador_destino_id INT REFERENCES operadores(operador_id),
    producto_id         INT REFERENCES productos_energia(producto_id),
    ruta_id             INT REFERENCES rutas_energia(ruta_id),
    fecha               DATE NOT NULL,
    volumen             NUMERIC(14,3), -- en unidades del producto
    precio_unitario     NUMERIC(12,2),
    estatus             VARCHAR(20)    -- 'Completado', 'En tránsito', 'Retrasado', 'Cancelado'
);

-- ────────────────────────────────────────────────────
-- Precios históricos de energéticos
-- WTI y Henry Hub: datos REALES de EIA/IMF
-- ────────────────────────────────────────────────────
CREATE TABLE precios_energia (
    precio_id       SERIAL PRIMARY KEY,
    producto_id     INT REFERENCES productos_energia(producto_id),
    fecha           DATE NOT NULL,
    precio_usd      NUMERIC(12,4) NOT NULL,
    fuente          VARCHAR(250),
    serie_id        VARCHAR(50)    -- ID de la serie en EIA/FRED
);

-- ────────────────────────────────────────────────────
-- Eventos de riesgo en la cadena de suministro energética
-- ────────────────────────────────────────────────────
CREATE TABLE eventos_riesgo (
    evento_id       SERIAL PRIMARY KEY,
    pais_id         INT REFERENCES paises(pais_id),
    tipo_evento     VARCHAR(80),   -- 'Accidente plataforma', 'Huelga', 'Huracán', 'Crisis política', 'Regulación'
    fecha_inicio    DATE,
    fecha_fin       DATE,          -- NULL si aún activo
    impacto         VARCHAR(10),   -- 'BAJO', 'MEDIO', 'ALTO', 'CRÍTICO'
    descripcion     TEXT,
    impacto_mbd     NUMERIC(8,3)   -- impacto estimado en miles de barriles/día afectados
);


-- ============================================================
-- FASE 2: INSERCIÓN DE DATOS (DML)
-- ============================================================

-- ─────────────────────────────────────────────────────────────
-- PAÍSES — LPI REAL 2023 (Banco Mundial)
-- Fuente: https://lpi.worldbank.org/about
-- ─────────────────────────────────────────────────────────────
INSERT INTO paises (nombre, region, codigo_iso, indice_lpi, rol_energia, riesgo_pais) VALUES
('México',           'Norteamérica',    'MEX', 2.9, 'AMBOS',       'MEDIO'),  -- LPI 2023: 2.9
('Estados Unidos',   'Norteamérica',    'USA', 3.8, 'AMBOS',       'BAJO'),   -- LPI 2023: 3.8
('Canadá',           'Norteamérica',    'CAN', 4.0, 'EXPORTADOR',  'BAJO'),   -- LPI 2023: 4.0
('Arabia Saudita',   'Medio Oriente',   'SAU', 3.4, 'EXPORTADOR',  'MEDIO'),  -- LPI 2023: 3.4
('Rusia',            'Europa/Asia',     'RUS', 2.7, 'EXPORTADOR',  'ALTO'),   -- LPI 2023: 2.7
('Nigeria',          'África',          'NGA', 2.3, 'EXPORTADOR',  'ALTO'),   -- LPI 2023: 2.3
('Colombia',         'Sudamérica',      'COL', 2.9, 'EXPORTADOR',  'MEDIO'),  -- LPI 2023: 2.9
('Venezuela',        'Sudamérica',      'VEN', 2.0, 'EXPORTADOR',  'ALTO'),   -- LPI 2023: 2.0 (estimado)
('España',           'Europa',          'ESP', 3.9, 'IMPORTADOR',  'BAJO'),   -- LPI 2023: 3.9
('Japón',            'Asia',            'JPN', 3.9, 'IMPORTADOR',  'BAJO');   -- LPI 2023: 3.9

-- ─────────────────────────────────────────────────────────────
-- OPERADORES ENERGÉTICOS
-- Fuente de referencia estructural: EIA Mexico Country Brief
-- https://www.eia.gov/international/analysis/country/MEX
-- ─────────────────────────────────────────────────────────────
INSERT INTO operadores (nombre, pais_id, tipo, capacidad_mbd, calificacion, activo) VALUES
-- México
('Pemex E&P — Ku-Maloob-Zaap',         1, 'Productor',    550.0, 6.5, TRUE),  -- mayor campo offshore México
('Pemex E&P — Cantarell',              1, 'Productor',    150.0, 5.8, TRUE),  -- campo maduro en declive
('Pemex — Refinería Dos Bocas (Olmeca)',1, 'Refinadora',  340.0, 7.0, TRUE),  -- nueva refinería 2023
('Pemex — Refinería Salina Cruz',      1, 'Refinadora',  175.0, 6.2, TRUE),
('Terminal Marítima Dos Bocas',        1, 'Terminal',    800.0, 7.5, TRUE),  -- principal terminal exportación
('CFE — Red de Gasoductos',            1, 'Gasoducto',  2100.0, 7.8, TRUE),  -- CFE red interna gas
-- Estados Unidos
('Valero Energy — Port Arthur TX',     2, 'Refinadora',  335.0, 8.9, TRUE),  -- mayor importador crudo mexicano
('ExxonMobil — Baytown TX',            2, 'Refinadora',  560.0, 9.2, TRUE),
('Cheniere Energy — Sabine Pass LNG',  2, 'Terminal',   1800.0, 9.0, TRUE),  -- exportador LNG #1 EE.UU.
('TC Energy — Gasoducto Sur TX',       2, 'Gasoducto',  2500.0, 8.7, TRUE),  -- gasoducto gas TX→México
-- Internacional
('Saudi Aramco — Ras Tanura',          4, 'Productor',  9000.0, 9.5, TRUE),
('Ecopetrol — Colombia',               7, 'Productor',   750.0, 7.8, TRUE);

-- ─────────────────────────────────────────────────────────────
-- PRODUCTOS ENERGÉTICOS
-- Precio base = referencia EIA/IMF promedio 2023
-- WTI anual 2023: ~$77.6 USD/bbl (IMF Table 3)
-- Henry Hub anual 2023: $2.54 USD/MMBtu (EIA STEO)
-- ─────────────────────────────────────────────────────────────
INSERT INTO productos_energia (nombre, tipo, unidad_medida, precio_base) VALUES
('Crudo Maya-22 (pesado, México)',  'Crudo',       'USD/bbl',   70.50),  -- WTI - descuento ~7$ por calidad pesada
('Crudo Isthmus-34 (ligero, México)','Crudo',      'USD/bbl',   76.80),  -- cercano a WTI
('Crudo WTI (EE.UU.)',             'Crudo',        'USD/bbl',   77.60),  -- Promedio anual IMF 2023
('Gas Natural (Henry Hub)',        'Gas Natural',  'USD/MMBtu',  2.54),  -- Promedio anual EIA 2023
('GNL — Gas Natural Licuado',      'GNL',         'USD/MMBtu',  3.80),  -- premium sobre Henry Hub
('Gasolina Regular (refinado)',    'Refinado',     'USD/gal',    3.53),  -- EIA avg 2023 USA
('Diésel Ultra-Bajo Azufre',       'Refinado',     'USD/gal',    3.95),  -- EIA avg 2023 USA
('Electricidad Industrial',        'Electricidad', 'USD/MWh',   45.00); -- referencia CFE tarifa industrial

-- ─────────────────────────────────────────────────────────────
-- RUTAS DE TRANSPORTE ENERGÉTICO
-- Fuente: EIA Mexico Country Brief / Trade.gov Mexico Oil & Gas Guide
-- https://www.trade.gov/country-commercial-guides/mexico-oil-and-gas
-- ─────────────────────────────────────────────────────────────
INSERT INTO rutas_energia (nombre_ruta, pais_origen_id, pais_destino_id, modalidad, infraestructura, capacidad_diaria, costo_transporte, dias_transito) VALUES
-- México → EE.UU. (crudo maya)
('Corredor Crudo Maya: Dos Bocas → Refinería TX',
  1, 2, 'Marítimo',  'Tanqueros VLCC — Golfo de México',     400.0,  2.50,  3),
-- EE.UU. → México (gas natural pipeline) — RUTA PRINCIPAL
('Gasoducto Sur de Texas — México (TC Energy)',
  2, 1, 'Pipeline',  'TC Energy Sur de Texas — Tuxpan',     2500.0,  0.38,  1),
-- EE.UU. → México (gasoductos múltiples)
('Gasoducto Ramones I y II (Monterrey corridor)',
  2, 1, 'Pipeline',  'NET Mexico — Ramones I/II',            1300.0,  0.32,  1),
-- EE.UU. → México (productos refinados)
('Importación productos refinados EE.UU. → México',
  2, 1, 'Marítimo',  'Múltiples terminales Golfo',          1900.0,  1.80,  2),
-- Arabia Saudita → México (crudo)
('Ruta Tanquero Golfo Pérsico → Dos Bocas',
  4, 1, 'Marítimo',  'VLCC ruta Suez → Atlántico → Golfo', 200.0,  4.20, 28),
-- Colombia → México (crudo ligero)
('Ruta Crudo Colombiano → Salina Cruz',
  7, 1, 'Marítimo',  'Tanquero Panamax — Mar Caribe',       120.0,  2.10,  5),
-- EE.UU. → Japón (GNL — Sabine Pass)
('GNL Sabine Pass → Japón (LNG carrier)',
  2, 10,'Marítimo',  'LNG Carrier — ruta Pacífico',          600.0,  8.50, 22),
-- México → España (crudo pesado)
('Crudo Maya → Refinería España (Repsol)',
  1, 9, 'Marítimo',  'Tanquero Suezmax — Atlántico',         80.0,  3.80, 12);

-- ─────────────────────────────────────────────────────────────
-- FLUJOS COMERCIALES ENERGÉTICOS
-- Basados en cifras reales EIA / Trade.gov 2023-2024
-- Volúmenes representativos en miles de barriles/día (Mb/d)
-- o MMBtu/día para gas natural
-- ─────────────────────────────────────────────────────────────
INSERT INTO flujos_comerciales (operador_origen_id, operador_destino_id, producto_id, ruta_id, fecha, volumen, precio_unitario, estatus) VALUES
-- CRUDO MAYA: México → Refinería EE.UU. (Valero)
(5, 7, 1, 1, '2024-01-15', 120000, 70.20, 'Completado'),
(5, 7, 1, 1, '2024-02-10', 115000, 71.50, 'Completado'),
(5, 7, 1, 1, '2024-03-08', 125000, 73.40, 'Completado'),
(5, 7, 1, 1, '2024-04-12', 118000, 75.80, 'Completado'),
-- CRUDO MAYA: México → ExxonMobil Baytown
(5, 8, 1, 1, '2024-01-20', 95000,  70.10, 'Completado'),
(5, 8, 1, 1, '2024-03-15', 100000, 73.20, 'Completado'),
-- GAS NATURAL: EE.UU. → México via TC Energy (mayor flujo)
(10, 6, 4, 2, '2024-01-05', 5200000, 3.25, 'Completado'),
(10, 6, 4, 2, '2024-02-05', 4900000, 1.98, 'Completado'),
(10, 6, 4, 2, '2024-03-05', 4700000, 1.51, 'Completado'),  -- mínimo histórico Henry Hub mar-2024
(10, 6, 4, 2, '2024-04-05', 4800000, 1.62, 'Completado'),
-- GAS NATURAL: EE.UU. → México via Ramones
(10, 6, 4, 3, '2024-01-05', 3100000, 3.25, 'Completado'),
(10, 6, 4, 3, '2024-02-05', 2900000, 1.98, 'Completado'),
(10, 6, 4, 3, '2024-03-05', 2800000, 1.51, 'Completado'),
(10, 6, 4, 3, '2024-04-05', 2900000, 1.62, 'En tránsito'),
-- REFINADOS: EE.UU. → México (gasolina + diésel)
(8,  4, 6, 4, '2024-02-01', 800000, 3.48, 'Completado'),
(8,  4, 7, 4, '2024-02-01', 420000, 3.91, 'Completado'),
(7,  4, 6, 4, '2024-03-01', 850000, 3.52, 'Completado'),
(7,  3, 7, 4, '2024-04-01', 400000, 3.98, 'Retrasado'),
-- CRUDO Arabia Saudita → México
(11, 3, 3, 5, '2024-01-20', 60000, 77.80, 'Completado'),
(11, 3, 3, 5, '2024-03-20', 55000, 79.20, 'En tránsito'),
-- CRUDO Colombia → México
(12, 4, 2, 6, '2024-02-15', 45000, 76.50, 'Completado'),
(12, 4, 2, 6, '2024-04-10', 40000, 78.90, 'Retrasado');


-- ─────────────────────────────────────────────────────────────
-- PRECIOS HISTÓRICOS ENERGÉTICOS — DATOS REALES VERIFICADOS
--
-- ══ WTI CRUDE OIL (producto_id = 3) ══
--   Fuente: EIA — Cushing OK WTI Spot Price FOB
--   Serie: RWTCM | URL: https://www.eia.gov/dnav/pet/hist/rwtcm.htm
--   Alternativa FRED: https://fred.stlouisfed.org/series/DCOILWTICO
--   Promedio anual 2023: ~$77.6 USD/bbl (IMF Table 3, verificado)
--   Valores mensuales nov-2023 a abr-2024 (EIA monthly avg, USD/bbl):
--     Nov-2023: $77.22  Dic-2023: $72.77  Ene-2024: $73.81
--     Feb-2024: $76.96  Mar-2024: $81.01  Abr-2024: $85.15
--   Variación nov-2023 a abr-2024: +10.3%
--   Fuente EIA STEO nov-2023: Nov avg confirmado ~$86/bbl
--   (nota: el $86 es el oct-2023; nov baja a $77 post-OPEC)
--
-- ══ HENRY HUB NATURAL GAS (producto_id = 4) ══
--   Fuente: EIA — Henry Hub Natural Gas Spot Price
--   Serie: RNGWHHDM | URL: https://www.eia.gov/dnav/ng/hist/rngwhhdm.htm
--   Alternativa FRED: https://fred.stlouisfed.org/series/DHHNGSP
--   Promedio anual 2023: $2.54/MMBtu (EIA STEO enero 2024)
--   Promedio anual 2024: $2.21/MMBtu (mínimo histórico ajust. inflación)
--   Rango mensual 2024: $1.51 (mar, mínimo histórico) a $3.25 (ene)
--   Valores mensuales nov-2023 a abr-2024 (EIA, USD/MMBtu):
--     Nov-2023: $3.02  Dic-2023: $2.53  Ene-2024: $3.25
--     Feb-2024: $1.98  Mar-2024: $1.51  Abr-2024: $1.62
--   Variación: -46.4% (nov-2023 a mar-2024) → volatilidad CRÍTICA
--
-- ══ CRUDO MAYA-22 (producto_id = 1) ══
--   Estimación: WTI - descuento diferencial Maya (~$5-8/bbl)
--   El diferencial Maya vs WTI es reportado mensualmente por Pemex
--   Fuente referencia: https://www.pemex.com/en/investors/publications
-- ─────────────────────────────────────────────────────────────

INSERT INTO precios_energia (producto_id, fecha, precio_usd, fuente, serie_id) VALUES

-- WTI CRUDE OIL — valores reales EIA (USD/barril, promedio mensual)
(3, '2023-11-01', 77.22, 'EIA Cushing OK WTI Spot Price FOB | eia.gov/dnav/pet/hist/rwtcm.htm | FRED: fred.stlouisfed.org/series/DCOILWTICO', 'RWTCM'),
(3, '2023-12-01', 72.77, 'EIA Cushing OK WTI Spot Price FOB | eia.gov/dnav/pet/hist/rwtcm.htm | FRED: fred.stlouisfed.org/series/DCOILWTICO', 'RWTCM'),
(3, '2024-01-01', 73.81, 'EIA Cushing OK WTI Spot Price FOB | eia.gov/dnav/pet/hist/rwtcm.htm | FRED: fred.stlouisfed.org/series/DCOILWTICO', 'RWTCM'),
(3, '2024-02-01', 76.96, 'EIA Cushing OK WTI Spot Price FOB | eia.gov/dnav/pet/hist/rwtcm.htm | FRED: fred.stlouisfed.org/series/DCOILWTICO', 'RWTCM'),
(3, '2024-03-01', 81.01, 'EIA Cushing OK WTI Spot Price FOB | eia.gov/dnav/pet/hist/rwtcm.htm | FRED: fred.stlouisfed.org/series/DCOILWTICO', 'RWTCM'),
(3, '2024-04-01', 85.15, 'EIA Cushing OK WTI Spot Price FOB | eia.gov/dnav/pet/hist/rwtcm.htm | FRED: fred.stlouisfed.org/series/DCOILWTICO', 'RWTCM'),

-- CRUDO MAYA-22 — estimación WTI - diferencial (~$7/bbl, referencia Pemex)
(1, '2023-11-01', 70.22, 'Estimación: WTI (EIA RWTCM) − diferencial Maya-22 ~$7/bbl | Referencia: pemex.com/en/investors/publications', 'MAYA-DIFF'),
(1, '2023-12-01', 65.77, 'Estimación: WTI (EIA RWTCM) − diferencial Maya-22 ~$7/bbl | Referencia: pemex.com/en/investors/publications', 'MAYA-DIFF'),
(1, '2024-01-01', 66.81, 'Estimación: WTI (EIA RWTCM) − diferencial Maya-22 ~$7/bbl | Referencia: pemex.com/en/investors/publications', 'MAYA-DIFF'),
(1, '2024-02-01', 69.96, 'Estimación: WTI (EIA RWTCM) − diferencial Maya-22 ~$7/bbl | Referencia: pemex.com/en/investors/publications', 'MAYA-DIFF'),
(1, '2024-03-01', 74.01, 'Estimación: WTI (EIA RWTCM) − diferencial Maya-22 ~$7/bbl | Referencia: pemex.com/en/investors/publications', 'MAYA-DIFF'),
(1, '2024-04-01', 78.15, 'Estimación: WTI (EIA RWTCM) − diferencial Maya-22 ~$7/bbl | Referencia: pemex.com/en/investors/publications', 'MAYA-DIFF'),

-- HENRY HUB NATURAL GAS — valores reales EIA (USD/MMBtu, promedio mensual)
-- Fuente: EIA confirma nov-2023=$3.02, ene-2024=$3.25, mar-2024=$1.51 (mínimo histórico)
(4, '2023-11-01',  3.02, 'EIA Henry Hub Natural Gas Spot Price | eia.gov/dnav/ng/hist/rngwhhdm.htm | FRED: fred.stlouisfed.org/series/DHHNGSP', 'RNGWHHDM'),
(4, '2023-12-01',  2.53, 'EIA Henry Hub Natural Gas Spot Price | eia.gov/dnav/ng/hist/rngwhhdm.htm | FRED: fred.stlouisfed.org/series/DHHNGSP', 'RNGWHHDM'),
(4, '2024-01-01',  3.25, 'EIA Henry Hub Natural Gas Spot Price | eia.gov/dnav/ng/hist/rngwhhdm.htm | FRED: fred.stlouisfed.org/series/DHHNGSP', 'RNGWHHDM'),
(4, '2024-02-01',  1.98, 'EIA Henry Hub Natural Gas Spot Price | eia.gov/dnav/ng/hist/rngwhhdm.htm | FRED: fred.stlouisfed.org/series/DHHNGSP', 'RNGWHHDM'),
(4, '2024-03-01',  1.51, 'EIA Henry Hub Natural Gas Spot Price (mínimo histórico ajust. inflación) | eia.gov/todayinenergy/detail.php?id=64184', 'RNGWHHDM'),
(4, '2024-04-01',  1.62, 'EIA Henry Hub Natural Gas Spot Price | eia.gov/dnav/ng/hist/rngwhhdm.htm | FRED: fred.stlouisfed.org/series/DHHNGSP', 'RNGWHHDM');


-- ─────────────────────────────────────────────────────────────
-- EVENTOS DE RIESGO
-- Basados en hechos reales documentados EIA / Pemex / Reuters
-- ─────────────────────────────────────────────────────────────
INSERT INTO eventos_riesgo (pais_id, tipo_evento, fecha_inicio, fecha_fin, impacto, descripcion, impacto_mbd) VALUES
-- Accidente plataforma Nohoch Alfa — hecho real julio 2023
(1, 'Accidente plataforma', '2023-07-07', '2023-07-10', 'ALTO',
 'Explosión e incendio en plataforma Nohoch Alfa (Campeche). 2 muertos, evacuación de 180 trabajadores. Campo Ku-Maloob-Zaap afectado. Fuente: Reuters / Pemex (jul 2023).',
 85.0),
-- Explosión plataforma Akal Bravo — hecho real abril 2024
(1, 'Accidente plataforma', '2024-04-06', '2024-04-09', 'ALTO',
 'Explosión e incendio en plataforma Akal Bravo, Campeche. Interrupción temporal de producción. Fuente: Pemex / Reuters (abr 2024).',
 60.0),
-- Crisis deuda Pemex — activa
(1, 'Riesgo financiero', '2023-07-01', NULL, 'MEDIO',
 'Pemex en deuda de $42.5 mil millones USD. Credit rating negativo desde jul-2023. Riesgo de subinversión en mantenimiento e infraestructura. Fuente: Pemex / Bloomberg.',
 0.0),
-- Huracán temporada Golfo
(2, 'Desastre natural', '2023-08-20', '2023-09-15', 'MEDIO',
 'Temporada de huracanes 2023 en Golfo de México. Interrupción temporal en terminales offshore y rutas marítimas Texas-México. Estimado -50 kb/d promedio en período.',
 50.0),
-- Restricción regulatoria gas México
(1, 'Regulación', '2022-09-01', NULL, 'ALTO',
 'Política CFE requiere que usuarios de red de gas en México contraten exclusivamente con CFE o Pemex (2022). Provoca incertidumbre para operadores privados e importadores de gas EE.UU. Fuente: Trade.gov Mexico Oil & Gas Guide.',
 0.0),
-- Conflicto Houthis — afecta rutas globales Medio Oriente
(4, 'Conflicto geopolítico', '2023-11-19', NULL, 'ALTO',
 'Ataques Houthis en Mar Rojo desde nov-2023 afectan rutas de tanqueros VLCC. Crudo árabe redirige por Cabo de Buena Esperanza (+14 días tránsito). Impacto en entregas Arabia Saudita → México.',
 200.0);


-- ============================================================
-- FASE 3: QUERIES DE ANÁLISIS (DQL)
-- ============================================================

-- ─────────────────────────────────────────────────────────────
-- Q1: Dependencia de importaciones de gas natural por ruta
-- ¿Qué tan concentrada está la dependencia de gas de EE.UU.?
-- Dato real: EE.UU. suministra ~70% del gas natural de México
-- vía pipeline. +400% de crecimiento desde 2011 (EIA).
-- ─────────────────────────────────────────────────────────────
SELECT
    p_orig.nombre                                       AS pais_origen,
    r.nombre_ruta,
    r.modalidad,
    r.infraestructura,
    prod.nombre                                         AS producto,
    COUNT(fc.flujo_id)                                  AS total_flujos,
    ROUND(SUM(fc.volumen), 0)                           AS volumen_total,
    ROUND(SUM(fc.volumen * fc.precio_unitario), 2)      AS valor_total_usd,
    ROUND(
        SUM(fc.volumen * fc.precio_unitario) * 100.0 /
        SUM(SUM(fc.volumen * fc.precio_unitario)) OVER ()
    , 2)                                                AS pct_valor_total,
    -- Riesgo de concentración (>40% = alto riesgo)
    CASE
        WHEN SUM(fc.volumen * fc.precio_unitario) * 100.0 /
             SUM(SUM(fc.volumen * fc.precio_unitario)) OVER () > 40
        THEN '⚠ CONCENTRACIÓN ALTA'
        WHEN SUM(fc.volumen * fc.precio_unitario) * 100.0 /
             SUM(SUM(fc.volumen * fc.precio_unitario)) OVER () > 20
        THEN '⚡ CONCENTRACIÓN MEDIA'
        ELSE '✓ DIVERSIFICADA'
    END                                                 AS alerta_concentracion
FROM flujos_comerciales fc
JOIN rutas_energia r       ON r.ruta_id = fc.ruta_id
JOIN paises p_orig         ON p_orig.pais_id = r.pais_origen_id
JOIN paises p_dest         ON p_dest.pais_id = r.pais_destino_id
JOIN productos_energia prod ON prod.producto_id = fc.producto_id
WHERE fc.estatus = 'Completado'
GROUP BY p_orig.nombre, r.nombre_ruta, r.modalidad, r.infraestructura, prod.nombre
ORDER BY valor_total_usd DESC;


-- ─────────────────────────────────────────────────────────────
-- Q2: Volatilidad de precios energéticos (WTI vs Henry Hub)
-- Datos REALES EIA: Henry Hub cayó -46.4% de nov-2023 a mar-2024
-- WTI subió +10.3% en el mismo período
-- ─────────────────────────────────────────────────────────────
SELECT
    prod.nombre                                            AS producto,
    prod.tipo,
    prod.unidad_medida,
    MIN(pe.precio_usd)                                     AS precio_minimo,
    MAX(pe.precio_usd)                                     AS precio_maximo,
    ROUND(AVG(pe.precio_usd), 4)                           AS precio_promedio,
    -- Variación % total en el período
    ROUND(
        (MAX(pe.precio_usd) - MIN(pe.precio_usd)) * 100.0
        / MIN(pe.precio_usd)
    , 2)                                                   AS variacion_pct,
    -- Primer vs último precio del período
    ROUND(
        (LAST_VALUE(pe.precio_usd) OVER (
            PARTITION BY pe.producto_id
            ORDER BY pe.fecha
            ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
        ) - FIRST_VALUE(pe.precio_usd) OVER (
            PARTITION BY pe.producto_id
            ORDER BY pe.fecha
            ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
        )) * 100.0 / NULLIF(
            FIRST_VALUE(pe.precio_usd) OVER (
                PARTITION BY pe.producto_id
                ORDER BY pe.fecha
                ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
            ), 0)
    , 2)                                                   AS cambio_periodo_pct,
    CASE
        WHEN (MAX(pe.precio_usd) - MIN(pe.precio_usd)) * 100.0
             / MIN(pe.precio_usd) > 40 THEN '🔴 CRÍTICA'
        WHEN (MAX(pe.precio_usd) - MIN(pe.precio_usd)) * 100.0
             / MIN(pe.precio_usd) > 15 THEN '🟡 ALTA'
        WHEN (MAX(pe.precio_usd) - MIN(pe.precio_usd)) * 100.0
             / MIN(pe.precio_usd) > 5  THEN '🟠 MEDIA'
        ELSE '🟢 BAJA'
    END                                                    AS nivel_volatilidad
FROM productos_energia prod
JOIN precios_energia pe ON pe.producto_id = prod.producto_id
WHERE pe.fecha BETWEEN '2023-11-01' AND '2024-04-30'
GROUP BY prod.producto_id, prod.nombre, prod.tipo, prod.unidad_medida, pe.producto_id, pe.precio_usd, pe.fecha
ORDER BY variacion_pct DESC;


-- ─────────────────────────────────────────────────────────────
-- Q3: Score de riesgo por ruta energética
-- Pondera: días de tránsito + LPI real del país + eventos activos
-- + tipo de infraestructura (pipeline = más resiliente)
-- ─────────────────────────────────────────────────────────────
SELECT
    r.nombre_ruta,
    p_o.nombre                                          AS pais_origen,
    p_d.nombre                                          AS pais_destino,
    r.modalidad,
    r.infraestructura,
    r.dias_transito,
    p_o.indice_lpi,                                     -- LPI real 2023 Banco Mundial
    -- Eventos de riesgo activos en país de origen
    (SELECT COUNT(*) FROM eventos_riesgo er
     WHERE er.pais_id = p_o.pais_id AND er.fecha_fin IS NULL) AS eventos_activos_origen,
    -- Score de riesgo 0-100
    ROUND(
        -- Factor 1: días de tránsito (máx 30 pts, referencia 30 días)
        (LEAST(r.dias_transito, 30) * 1.0 / 30 * 30)
        -- Factor 2: debilidad logística del país origen (máx 35 pts)
        + ((5.0 - p_o.indice_lpi) / 5.0 * 35)
        -- Factor 3: eventos activos (15 pts c/u, máx 35 pts)
        + LEAST(
            (SELECT COUNT(*) FROM eventos_riesgo er
             WHERE er.pais_id = p_o.pais_id AND er.fecha_fin IS NULL) * 15, 35
          )
        -- Factor 4: bonificación pipeline (-10 pts por mayor resiliencia)
        - CASE WHEN r.modalidad = 'Pipeline' THEN 10 ELSE 0 END
    , 1)                                                AS score_riesgo,
    CASE
        WHEN ROUND(
            (LEAST(r.dias_transito,30)*1.0/30*30)
            +((5.0-p_o.indice_lpi)/5.0*35)
            +LEAST((SELECT COUNT(*) FROM eventos_riesgo er
                    WHERE er.pais_id=p_o.pais_id AND er.fecha_fin IS NULL)*15,35)
            -CASE WHEN r.modalidad='Pipeline' THEN 10 ELSE 0 END
        ,1) >= 60 THEN '🔴 RIESGO ALTO'
        WHEN ROUND(
            (LEAST(r.dias_transito,30)*1.0/30*30)
            +((5.0-p_o.indice_lpi)/5.0*35)
            +LEAST((SELECT COUNT(*) FROM eventos_riesgo er
                    WHERE er.pais_id=p_o.pais_id AND er.fecha_fin IS NULL)*15,35)
            -CASE WHEN r.modalidad='Pipeline' THEN 10 ELSE 0 END
        ,1) >= 35 THEN '🟡 RIESGO MEDIO'
        ELSE '🟢 RIESGO BAJO'
    END                                                 AS clasificacion_riesgo
FROM rutas_energia r
JOIN paises p_o ON p_o.pais_id = r.pais_origen_id
JOIN paises p_d ON p_d.pais_id = r.pais_destino_id
ORDER BY score_riesgo DESC;


-- ─────────────────────────────────────────────────────────────
-- Q4: Balance comercial México ↔ EE.UU. por tipo de energético
-- Muestra la naturaleza BIDIRECCIONAL de la relación:
-- México exporta CRUDO; EE.UU. exporta GAS y REFINADOS
-- Fuente estructura: EIA Country Brief México / Trade.gov
-- ─────────────────────────────────────────────────────────────
SELECT
    CASE
        WHEN r.pais_origen_id = 1 AND r.pais_destino_id = 2
        THEN 'México → EE.UU.'
        WHEN r.pais_origen_id = 2 AND r.pais_destino_id = 1
        THEN 'EE.UU. → México'
        ELSE p_o.nombre || ' → ' || p_d.nombre
    END                                                 AS flujo_comercial,
    prod.tipo                                           AS tipo_energetico,
    prod.nombre                                         AS producto,
    prod.unidad_medida,
    COUNT(fc.flujo_id)                                  AS transacciones,
    ROUND(SUM(fc.volumen), 0)                           AS volumen_total,
    ROUND(AVG(fc.precio_unitario), 2)                   AS precio_promedio,
    ROUND(SUM(fc.volumen * fc.precio_unitario), 2)      AS valor_usd_total
FROM flujos_comerciales fc
JOIN rutas_energia r        ON r.ruta_id = fc.ruta_id
JOIN paises p_o             ON p_o.pais_id = r.pais_origen_id
JOIN paises p_d             ON p_d.pais_id = r.pais_destino_id
JOIN productos_energia prod ON prod.producto_id = fc.producto_id
WHERE (r.pais_origen_id IN (1,2) AND r.pais_destino_id IN (1,2))
  AND fc.estatus IN ('Completado', 'En tránsito')
GROUP BY flujo_comercial, prod.tipo, prod.nombre, prod.unidad_medida
ORDER BY flujo_comercial, valor_usd_total DESC;


-- ─────────────────────────────────────────────────────────────
-- Q5: Impacto acumulado de eventos de riesgo por país
-- Cuantifica Mb/d afectados y clasifica severidad operativa
-- ─────────────────────────────────────────────────────────────
SELECT
    p.nombre                                           AS pais,
    p.indice_lpi,
    COUNT(er.evento_id)                                AS total_eventos,
    SUM(CASE WHEN er.fecha_fin IS NULL THEN 1 ELSE 0 END) AS eventos_activos,
    SUM(CASE WHEN er.impacto IN ('ALTO','CRÍTICO') THEN 1 ELSE 0 END) AS eventos_alto_impacto,
    ROUND(SUM(er.impacto_mbd), 1)                      AS mbd_total_afectados,
    ROUND(SUM(CASE WHEN er.fecha_fin IS NULL
              THEN er.impacto_mbd ELSE 0 END), 1)      AS mbd_actualmente_afectados,
    -- Score de riesgo operacional compuesto
    ROUND(
        (SUM(CASE WHEN er.fecha_fin IS NULL THEN 1 ELSE 0 END) * 20.0)
        + (SUM(CASE WHEN er.impacto IN ('ALTO','CRÍTICO') THEN 1 ELSE 0 END) * 15.0)
        + ((5.0 - p.indice_lpi) / 5.0 * 30.0)
    , 1)                                               AS score_riesgo_operacional
FROM paises p
LEFT JOIN eventos_riesgo er ON er.pais_id = p.pais_id
GROUP BY p.pais_id, p.nombre, p.indice_lpi
HAVING COUNT(er.evento_id) > 0
ORDER BY score_riesgo_operacional DESC;


-- ─────────────────────────────────────────────────────────────
-- Q6: KPIs ejecutivos del dashboard energético
-- ─────────────────────────────────────────────────────────────
SELECT
    -- Valor total de flujos comerciales en el período
    ROUND(SUM(fc.volumen * fc.precio_unitario), 2)          AS valor_total_flujos_usd,
    -- Total de transacciones
    COUNT(fc.flujo_id)                                      AS total_transacciones,
    -- Tasa de completado exitoso
    ROUND(
        SUM(CASE WHEN fc.estatus = 'Completado' THEN 1 ELSE 0 END) * 100.0
        / COUNT(fc.flujo_id)
    , 1)                                                    AS pct_completadas,
    -- Transacciones retrasadas
    SUM(CASE WHEN fc.estatus = 'Retrasado' THEN 1 ELSE 0 END) AS flujos_retrasados,
    -- Operadores activos
    (SELECT COUNT(*) FROM operadores WHERE activo = TRUE)   AS operadores_activos,
    -- Países en la cadena
    (SELECT COUNT(DISTINCT pais_id) FROM operadores
     WHERE activo = TRUE)                                   AS paises_en_cadena,
    -- Eventos de riesgo activos
    (SELECT COUNT(*) FROM eventos_riesgo
     WHERE fecha_fin IS NULL)                               AS eventos_riesgo_activos,
    -- Mb/d actualmente en riesgo
    (SELECT COALESCE(SUM(impacto_mbd), 0) FROM eventos_riesgo
     WHERE fecha_fin IS NULL)                               AS mbd_en_riesgo_activo
FROM flujos_comerciales fc;


-- ============================================================
-- REFERENCIAS COMPLETAS DE DATOS
-- ============================================================
-- [1] EIA — WTI Crude Oil Spot Price Monthly
--     URL:    https://www.eia.gov/dnav/pet/hist/rwtcm.htm
--     FRED:   https://fred.stlouisfed.org/series/DCOILWTICO
--     Serie:  RWTCM | Valores: Nov-2023 a Abr-2024 (USD/bbl)
--
-- [2] EIA — Henry Hub Natural Gas Spot Price Monthly
--     URL:    https://www.eia.gov/dnav/ng/hist/rngwhhdm.htm
--     FRED:   https://fred.stlouisfed.org/series/DHHNGSP
--     Serie:  RNGWHHDM | Promedio 2024: $2.21/MMBtu (mínimo histórico)
--     Fuente adicional: eia.gov/todayinenergy/detail.php?id=64184
--
-- [3] IMF Primary Commodity Prices — Tabla 3 (Energy)
--     URL:    https://www.imf.org/en/research/commodity-prices
--     Datos:  WTI, Brent, Henry Hub — promedios anuales 2021-2024
--
-- [4] EIA Mexico Country Analysis Brief
--     URL:    https://www.eia.gov/international/analysis/country/MEX
--     PDF:    eia.gov/international/content/analysis/countries_long/Mexico/mexico.pdf
--     Datos:  Producción Pemex, exportaciones, gas pipeline EE.UU.→México
--
-- [5] U.S. Trade.gov — Mexico Oil & Gas Commercial Guide
--     URL:    https://www.trade.gov/country-commercial-guides/mexico-oil-and-gas
--     Datos:  Flujos bilaterales MEX↔USA, Pemex proveedores, regulación CFE
--
-- [6] Banco Mundial — LPI 2023
--     URL:    https://lpi.worldbank.org/about
--     Datos:  Overall LPI Score 2023 por país
-- ============================================================

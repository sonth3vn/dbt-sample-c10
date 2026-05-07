# Best Practices: dbt cho Reporting Team

## Muc luc

1. [Boi canh](#1-boi-canh)
2. [To chuc Sources - Nguon du lieu chia se](#2-to-chuc-sources---nguon-du-lieu-chia-se)
3. [Phan tach Ownership - Ai so huu cai gi](#3-phan-tach-ownership---ai-so-huu-cai-gi)
4. [Staging Layer - Lop bao ve](#4-staging-layer---lop-bao-ve)
5. [Thoa thuan voi Team Dev OLTP](#5-thoa-thuan-voi-team-dev-oltp)
6. [Quan ly Nhieu Stores/Views](#6-quan-ly-nhieu-storesviews)
7. [Exposures - Dinh nghia dau ra](#7-exposures---dinh-nghia-dau-ra)
8. [Testing o Level Nguon](#8-testing-o-level-nguon)
9. [Huong dan viet Store Bao cao Moi](#9-huong-dan-viet-store-bao-cao-moi)
10. [Coding Convention](#10-coding-convention)
11. [Quy uoc Git](#11-quy-ucc-git)
12. [Checklist Trien khai](#12-checklist-trien-khai)

---

## 1. Boi canh

### 1.1 Dac diem du an

| Dac diem | Mo ta |
|-----------|-------|
| **Team Reporting** | tach roi voi team dev OLTP |
| **Pham vi** | Bao cao, phan tich (khong can thiep business logic) |
| **Nguon du lieu** | Query chung vao bang nguon voi team dev |
| **Objects rieng** | Nhieu stored procedures, views rieng cho reporting |
| **Moi quan he** | Phu thuoc vao schema do team dev quan ly |

### 1.2 Rui ro chinh

```
+--------------------------------------------------------------------+
|  TEAM DEV thay doi schema (rename column, drop table)              |
|                              |                                     |
|                              v                                     |
|  +----------------------------------------------------------+     |
|  | dbt cua ban BREAK - khong biet thay doi gi               |     |
|  +----------------------------------------------------------+     |
|                              |                                     |
|                              v                                     |
|  +----------------------------------------------------------+     |
|  | Phai debug, sua gap, anh huong bao cao                   |     |
|  +----------------------------------------------------------+     |
+--------------------------------------------------------------------+
```

---

## 2. To chuc Sources - Nguon du lieu chia se

### 2.1 Nguyen tac vang

> **Treat your sources as external APIs**
> 
> Ban khong kiem soat duoc source tables, nen luon co "contract" ro rang va staging layer nhu mot abstraction layer.

### 2.2 Cau truc sources.yml

```yaml
# models/sources.yml
version: 2

sources:
  # Nguon tu team OLTP - READ ONLY
  - name: qlpn_source
    description: Nguon tu he thong OLTP cua team dev - schema chia se
    database: PDB1
    schema: QLPN
    freshness:
      warn_after: {count: 12, period: hour}
      error_after: {count: 24, period: hour}
    
    tables:
      - name: PN_THI_HANH_AN
        description: Bang thi hanh an
        identifier: PN_THI_HANH_AN
        
      - name: GIAM_THOI_HANS
        description: Bang giam thoi han
        identifier: GIAM_THOI_HANS
```

### 2.3 Cach su dung trong model

```sql
-- DUNG: Dung source()
SELECT
    pham_nhan_id,
    ngay_bat,
    tha_an_phat
FROM {{ source('qlpn_source', 'PN_THI_HANH_AN') }}


-- SAI: Hardcode truc tiep
SELECT * FROM QLPN.PN_THI_HANH_AN
```

**Loi ich:** Khi team dev doi ten bang, chi can update `sources.yml`, khong can sua code trong models.

---

## 3. Phan tach Ownership - Ai so huu cai gi

### 3.1 So do Ownership

```
+--------------------------------------------------------------------+
|                        TEAM DEV (OLTP)                              |
|                                                                    |
|  +----------------------------------+  +------------------------+   |
|  | Tables goc (QLPN schema)        |  | Business Logic         |   |
|  |   - PN_THI_HANH_AN               |  |   - SP_TINH_NGAY...   |   |
|  |   - GIAM_THOI_HANS               |  |   - Triggers           |   |
|  +----------------------------------+  +------------------------+   |
|                              |                                      |
|                              | SELECT only (read-only)              |
+------------------------------+--------------------------------------+
                               |
                               v
+--------------------------------------------------------------------+
|                      REPORTING TEAM (dbt)                           |
|                                                                    |
|  +------------------------------------------------------------+  |
|  | models/                                                     |  |
|  |                                                             |  |
|  |   sources.yml         <- Dinh nghia nguon chia se           |  |
|  |   staging/           <- Lop staging (buffer layer)          |  |
|  |   intermediate/      <- Logic trung gian                    |  |
|  |   marts/             <- Final fact/dim tables              |  |
|  +------------------------------------------------------------+  |
|                                                                    |
|  +------------------------------------------------------------+  |
|  | OWN: QLPN_REPORTING schema                                  |  |
|  +------------------------------------------------------------+  |
+--------------------------------------------------------------------+
```

### 3.2 Quy tac phan chia

| Object | Owner | Quyen cua Reporting Team |
|--------|-------|--------------------------|
| `QLPN.PN_THI_HANH_AN` | Team Dev | **Chi SELECT** |
| `QLPN.GIAM_THOI_HANS` | Team Dev | **Chi SELECT** |
| `QLPN_REPORTING.STG_*_DBT` | Reporting | **Full control** |
| `QLPN_REPORTING.INT_*_DBT` | Reporting | **Full control** |
| `QLPN_REPORTING.FCT_*_DBT` | Reporting | **Full control** |

---

## 4. Staging Layer - Lop bao ve

### 4.1 Tai sao can Staging Layer?

```
+--------------------------------------------------------------------+
|  TEAM DEV thay doi column: THA_AN_PHAT -> THA_AN_PHAT_GOC         |
|                               |                                    |
|                               v                                    |
|  +----------------------------------------------------------+      |
|  | NEU KHONG CO STAGING:                                    |      |
|  |   Phai sua 10+ models tro vao column do                   |      |
|  +----------------------------------------------------------+      |
|                               |                                    |
|                               v                                    |
|  +----------------------------------------------------------+      |
|  | NEU CO STAGING:                                           |      |
|  |   Chi sua 1 staging model                                 |      |
|  |   Tat ca models phia sau tu dong duoc bao ve             |      |
|  +----------------------------------------------------------+      |
+--------------------------------------------------------------------+
```

### 4.2 Vi du Staging Model

```sql
-- models/staging/_tinh_ngay_het_an_general/stg_pn_thi_hanh_an.sql
{{
    config(
        alias='STG_PN_THI_HANH_AN_DBT',
        schema='QLPN_REPORTING',
        materialized='view',
        tags=['staging', 'tinh_ngay_het_an_general', 'source'],
        meta={
            'owner': 'Reporting Team',
            'category': 'tinh_ngay_het_an_general',
            'source_table': 'PN_THI_HANH_AN'
        }
    )
}}

SELECT
    THA_PNLAI_LICH_ID AS pham_nhan_id,
    THA_NGAY_BAT      AS ngay_bat,
    THA_AN_PHAT_GOC   AS tha_an_phat_goc
FROM {{ source('qlpn_source', 'PN_THI_HANH_AN') }}
```

---

## 5. Thoa thuan voi Team Dev OLTP

### 5.1 Cac loai Schema

| Loai Schema | Mo ta | Ai thay doi | Bao truoc |
|-------------|-------|-------------|-----------|
| **Frozen** | Schema on dinh, it thay doi | Team Dev (hieu khi) | 30 ngay |
| **Mutable** | Co the thay doi theo business | Team Dev | 7 ngay |
| **Private** | Schema rieng cua reporting | Reporting Team | Khong can |

### 5.2 Yeu cau cap quyen

```sql
-- Yeu cau DBA thuc hien (chi can lam 1 lan)

-- 1. Tao user cho reporting
CREATE USER REPORTING_USER IDENTIFIED BY "SecurePassword123";
GRANT CREATE SESSION TO REPORTING_USER;

-- 2. Cap quyen SELECT tren cac bang nguon
GRANT SELECT ON QLPN.PN_THI_HANH_AN TO REPORTING_USER;
GRANT SELECT ON QLPN.GIAM_THOI_HANS TO REPORTING_USER;
-- ... cac bang khac

-- 3. Cap quyen tao object trong schema rieng
GRANT CREATE VIEW TO REPORTING_USER;
GRANT CREATE MATERIALIZED VIEW TO REPORTING_USER;
```

---

## 6. Quan ly Nhieu Stores/Views

### 6.1 Cau truc thu muc theo Store

```
models/
|
|-- staging/
|   |-- schema.yml
|   |
|   |-- _tinh_ngay_het_an_general/      <- Store: Tinh ngay het an GENERAL
|   |   |-- stg_pn_thi_hanh_an.sql
|   |   |-- stg_tron_trais.sql
|   |   |-- stg_tam_dinh_chis.sql
|   |   |-- stg_hoan_thi_hanh_ans.sql
|   |   |-- stg_giam_thoi_hans.sql
|   |   |-- stg_pn_ket_thuc_ra_train.sql
|   |
|   |-- _tinh_ngay_het_an_chuan/        <- Store: Tinh ngay het an CHUAN
|       |-- stg_pn_thi_hanh_an_chuan.sql
|       |-- stg_giam_thoi_hans_chuan.sql
|       |-- stg_pn_ket_thuc_ra_train_chuan.sql
|
|-- intermediate/
|   |-- _tinh_ngay_het_an_general/
|   |   |-- int_pn_sentence_base.sql
|   |   |-- int_pn_sentence_adjustments.sql
|   |
|   |-- _tinh_ngay_het_an_chuan/
|       |-- int_pn_sentence_base_chuan.sql
|
|-- marts/
    |-- _tinh_ngay_het_an_general/
    |   |-- fct_pn_sinh_con.sql
    |
    |-- _tinh_ngay_het_an_chuan/
        |-- fct_pn_sinh_con_chuan.sql
```

---

## 7. Exposures - Dinh nghia dau ra

### 7.1 Tai sao can Exposures?

Exposures giup:
- Team dev/bien/phan tich hieu duoc dbt cua ban tao ra cai gi
- Lineage graph hien thi day du
- Xac dinh downstream dependencies

### 7.2 Vi du exposures.yml

```yaml
# models/exposures.yml
version: 2

exposures:
  - name: fct_pn_sinh_con_general
    description: |
      Bang fact tinh toan an phat cho TINH_NGAY_HET_AN_GENERAL.
    type: table
    maturity: high
    owner:
      name: Reporting Team
      email: reporting-team@company.com
    
    depends_on:
      - ref('fct_pn_sinh_con')
    
    meta:
      schedule: "0 6 * * *"
      category: tinh_ngay_het_an_general
      upstream_sp: SP_TINH_NGAY_HET_AN_GENERAL
```

---

## 8. Testing o Level Nguon

### 8.1 Tai sao test o source?

```
+--------------------------------------------------------------------+
|  Source table co column THA_AN_PHAT                                 |
|                          |                                          |
|                          v                                          |
|  +----------------------------------------------------------+      |
|  | dbt source test: NOT NULL, UNIQUE                       |      |
|  |                                                               |      |
|  | Neu test FAIL -> Team Dev da thay doi -> Canh bao som    |      |
|  +----------------------------------------------------------+      |
+--------------------------------------------------------------------+
```

### 8.2 Source-level Tests

```yaml
# models/sources.yml
sources:
  - name: qlpn_source
    database: PDB1
    schema: QLPN
    
    tables:
      - name: PN_THI_HANH_AN
        columns:
          - name: ID
            tests:
              - unique
              - not_null
          
          - name: THA_AN_PHAT_GOC
            tests:
              - not_null
```

---

## 9. Huong dan viet Store Bao cao Moi

Huong dan day du cac buoc de tao mot store bao cao moi trong dbt.

### 9.1 Quy trinh tong quan

```
1. Phan tich yeu cau
   |
   v
2. Xac dinh nguon du lieu can thiet
   |
   v
3. Tao folder theo store
   |
   v
4. Viet Staging Models
   |
   v
5. Viet Intermediate Models (neu can)
   |
   v
6. Viet Final Fact/Dim Model (Mart)
   |
   v
7. Them documentation (schema.yml)
   |
   v
8. Them exposures.yml (neu la dau ra chinh)
   |
   v
9. Compile & Test
   |
   v
10. Code Review & Merge
```

### 9.2 Buoc 1: Phan tich yeu cau

Truoc khi bat dau, can xac dinh:

| Cau hoi | Vi du |
|---------|-------|
| Store nay tuong ung voi SP nao? | `SP_TINH_NGAY_HET_AN_GENERAL` |
| Logic co khac biet giua GENERAL va CHUAN? | Co - CHUAN khong co Tron/TDC/Hoan |
| Can bao nhieu source tables? | 6 bang: THA, GTH, KTRT, TRON, TDC, HOAN |
| Output la fact hay dim? | Fact table |

### 9.3 Buoc 2: Xac dinh cau truc folder

**Quy tac dat ten folder:**
- Folder = ten SP goc, viet thuong, noi them dau `_`
- Vi du: `SP_TINH_NGAY_HET_AN_GENERAL` -> `_tinh_ngay_het_an_general`

**Vi du cau truc folder moi:**

```
models/
|-- staging/
|   |-- _tinh_ngay_het_an_general/     <- Tao folder moi
|   |   |-- stg_pn_thi_hanh_an.sql     <- Staging 1
|   |   |-- stg_giam_thoi_hans.sql     <- Staging 2
|   |   |-- stg_pn_ket_thuc_ra_train.sql
|   |
|-- intermediate/
|   |-- _tinh_ngay_het_an_general/
|   |   |-- int_pn_sentence_base.sql
|   |
|-- marts/
    |-- _tinh_ngay_het_an_general/
        |-- fct_pn_sinh_con.sql
```

### 9.4 Buoc 3: Tao folder

```bash
# Tao folder cho store moi
mkdir models/staging/_store_moi
mkdir models/intermediate/_store_moi
mkdir models/marts/_store_moi
```

### 9.5 Buoc 4: Viet Staging Models

#### 9.5.1 Cu phap Staging Model

```sql
{# ============================================================
   MODEL: stg_<ten_bang_nguon>
   LAYER: staging
   CATEGORY: <ten_store>
   
   Purpose: Mo ta ngan gon muc dich cua model
   
   Dependencies:
   - Source: <ten_source>.<ten_bang>
   
   Upstream SP: <ten_sp_goc> (neu co)
   ============================================================ #}

{{
    config(
        alias='STG_<TEN_BANG_UPPER>_DBT',
        schema='QLPN_REPORTING',
        materialized='view',
        tags=['staging', '<ten_store>', '<chuyen_nganh>'],
        meta={
            'owner': 'Reporting Team',
            'category': '<ten_store>',
            'source_table': '<TEN_BANG_UPPER>'
        }
    )
}}

WITH source_data AS (
    SELECT
        ID,
        COL_1,
        COL_2,
        COL_3,
        IS_DELETED
    FROM {{ source('<ten_source>', '<TEN_BANG_nguon>') }}
    WHERE NVL(IS_DELETED, 0) = 0
)

SELECT
    COL_1 AS column_1_rename,
    COL_2 AS column_2_rename,
    COL_3 AS column_3_rename,
    
    -- Cac cot tinh toan neu can
    CAST(COL_DATE AS DATE) AS date_column
    
FROM source_data
```

#### 9.5.2 Vi du Staging Model day du

```sql
{# ============================================================
   MODEL: stg_pn_thi_hanh_an
   LAYER: staging
   CATEGORY: tinh_ngay_het_an_general
   
   Purpose: Staging cho bang thi hanh an - parse text, rename columns
   
   Dependencies:
   - Source: qlpn_source.PN_THI_HANH_AN
   
   Upstream SP: SP_TINH_NGAY_HET_AN_GENERAL
   ============================================================ #}

{{
    config(
        alias='STG_PN_THI_HANH_AN_DBT',
        schema='QLPN_REPORTING',
        materialized='view',
        tags=['staging', 'tinh_ngay_het_an_general', 'source'],
        meta={
            'owner': 'Reporting Team',
            'category': 'tinh_ngay_het_an_general',
            'source_table': 'PN_THI_HANH_AN'
        }
    )
}}

WITH source_data AS (
    SELECT
        ID,
        THA_PNLAI_LICH_ID,
        THA_NGAY_BAT,
        THA_AN_PHAT_GOC,
        THA_THOI_GIAN_TAM_GIAM,
        CREATION_TIME,
        IS_DELETED
    FROM {{ source('qlpn_source', 'PN_THI_HANH_AN') }}
    WHERE NVL(IS_DELETED, 0) = 0
)

SELECT 
    THA_PNLAI_LICH_ID AS pham_nhan_id,
    CAST(THA_NGAY_BAT AS DATE) AS ngay_bat,
    TO_NUMBER(TO_CHAR(CAST(THA_NGAY_BAT AS DATE), 'YYYYMMDD')) AS ngay_bat_112,
    
    -- Parse text thanh so
    {{ fn_parse_thoi_gian_text('THA_AN_PHAT_GOC', 'nam') }} AS an_phat_nam,
    {{ fn_parse_thoi_gian_text('THA_AN_PHAT_GOC', 'thang') }} AS an_phat_thang,
    {{ fn_parse_thoi_gian_text('THA_AN_PHAT_GOC', 'ngay') }} AS an_phat_ngay,
    
    -- Flags
    CASE WHEN LOWER(THA_AN_PHAT_GOC) LIKE '%tu hinh%' THEN 1 ELSE 0 END AS is_tu_hinh,
    CASE WHEN LOWER(THA_AN_PHAT_GOC) LIKE '%chung than%' THEN 1 ELSE 0 END AS is_chung_than,
    
    -- Original text for reference
    THA_AN_PHAT_GOC,
    THA_THOI_GIAN_TAM_GIAM,
    
    CREATION_TIME
FROM source_data
```

### 9.6 Buoc 5: Viet Intermediate Models

#### 9.6.1 Cu phap Intermediate Model

```sql
{# ============================================================
   MODEL: int_<ten_model>
   LAYER: intermediate
   CATEGORY: <ten_store>
   
   Purpose: Mo ta ngan gon muc dich
   
   Dependencies:
   - <ref to staging or intermediate models>
   
   Upstream SP: <ten_sp_goc>
   ============================================================ #}

{{
    config(
        alias='INT_<TEN_MODEL_UPPER>_DBT',
        schema='QLPN_REPORTING',
        materialized='view',
        tags=['intermediate', '<ten_store>', '<chuyen_nganh>'],
        meta={
            'owner': 'Reporting Team',
            'category': '<ten_store>',
            'upstream_sp': '<ten_sp>'
        }
    )
}}

-- CTE 1: Base data
base AS (
    SELECT
        col1,
        col2
    FROM {{ ref('<staging_model_1>') }}
),

-- CTE 2: Join voi model khac
joined AS (
    SELECT
        b.col1,
        b.col2,
        s.col3
    FROM base b
    LEFT JOIN {{ ref('<staging_model_2>') }} s
        ON b.id = s.id
)

SELECT * FROM joined
```

#### 9.6.2 Vi du Intermediate Model day du

```sql
{# ============================================================
   MODEL: int_pn_sentence_base
   LAYER: intermediate
   CATEGORY: tinh_ngay_het_an_general
   
   Purpose: Ket hop base sentence voi release info
   
   Dependencies:
   - stg_pn_thi_hanh_an
   - stg_pn_ket_thuc_ra_train
   
   Upstream SP: SP_TINH_NGAY_HET_AN_GENERAL
   ============================================================ #}

{{
    config(
        alias='INT_PN_SENTENCE_BASE_DBT',
        schema='QLPN_REPORTING',
        materialized='view',
        tags=['intermediate', 'tinh_ngay_het_an_general', 'sentence'],
        meta={
            'owner': 'Reporting Team',
            'category': 'tinh_ngay_het_an_general',
            'upstream_sp': 'SP_TINH_NGAY_HET_AN_GENERAL'
        }
    )
}}

SELECT
    tha.pham_nhan_id,
    tha.ngay_bat_112,
    tha.ngay_bat,
    
    -- An phat goc
    tha.an_phat_nam,
    tha.an_phat_thang,
    tha.an_phat_ngay,
    
    -- Special sentence types
    tha.is_chung_than,
    tha.is_tu_hinh,
    
    -- Check if released
    CASE WHEN ktrt.ngay_ra_trai IS NOT NULL THEN 1 ELSE 0 END AS da_ra_trai,
    ktrt.ngay_ra_trai
    
FROM {{ ref('stg_pn_thi_hanh_an') }} tha
LEFT JOIN {{ ref('stg_pn_ket_thuc_ra_train') }} ktrt
    ON tha.pham_nhan_id = ktrt.pham_nhan_id
```

### 9.7 Buoc 6: Viet Final Fact/Dim Model (Mart)

#### 9.7.1 Cu phap Mart Model

```sql
{# ============================================================
   MODEL: fct_<ten_model>
   LAYER: marts
   CATEGORY: <ten_store>
   TYPE: fact
   
   Purpose: Final output - tat ca tinh toan business logic
   
   Logic:
   - <Mo ta thuat toan>
   
   Dependencies:
   - <ref to intermediate or staging models>
   
   Upstream SP: <ten_sp_goc>
   ============================================================ #}

{{
    config(
        alias='FCT_<TEN_MODEL_UPPER>_DBT',
        schema='QLPN_REPORTING',
        materialized='view',
        tags=['marts', '<ten_store>', '<chuyen_nganh>', 'fact'],
        meta={
            'owner': 'Reporting Team',
            'category': '<ten_store>',
            'upstream_sp': '<ten_sp>',
            'sensitivity': 'high'
        }
    )
}}

WITH base AS (
    SELECT
        col1,
        col2
    FROM {{ ref('<intermediate_model>') }}
),

calc AS (
    SELECT
        col1,
        -- Tinh toan 1
        col2 * 365 AS total_days,
        -- Tinh toan 2
        CASE WHEN col3 > 0 THEN col3 ELSE 0 END AS adjusted_value
    FROM base
)

SELECT
    col1 AS primary_key,
    col2 AS output_column,
    total_days,
    adjusted_value,
    
    -- Trang thai
    CASE 
        WHEN col3 = 0 THEN 'COMPLETED'
        ELSE 'IN_PROGRESS'
    END AS status,
    
    CURRENT_DATE AS ngay_tinh_toan
    
FROM calc
```

### 9.8 Buoc 7: Them Documentation (schema.yml)

```yaml
# models/<layer>/schema.yml
version: 2

models:
  - name: <ten_model>
    description: |
      Mo ta chi tiet model nay lam gi.
      
      **Dependencies:**
      - <staging/intermediate model 1>
      - <staging/intermediate model 2>
      
      **Logic:**
      - <buoc tinh toan 1>
      - <buoc tinh toan 2>
      
      **Upstream SP:** <ten_sp_goc>
    config:
      alias: <ALIAS_DBT>
      schema: <schema_name>
    
    columns:
      - name: primary_key_column
        description: Khoa chinh cua bang
        tests:
          - not_null
          - unique
      
      - name: calculated_column
        description: Cot duoc tinh toan tu ...
        tests:
          - not_null
      
      - name: status_column
        description: Trang thai: A, B, C
        tests:
          - dbt_expectations.expect_column_value_lengths_to_be_between:
              min_value: 1
              max_value: 20
```

### 9.9 Buoc 8: Them Exposures (neu la dau ra chinh)

```yaml
# models/exposures.yml
exposures:
  - name: <ten_exposure>
    description: |
      Mo ta dau ra nay.
      
      **Upstream SP:** <ten_sp_goc>
    type: table
    maturity: high
    owner:
      name: Reporting Team
      email: reporting-team@company.com
    
    depends_on:
      - ref('<ten_fact_model>')
    
    meta:
      schedule: "0 6 * * *"
      sla_minutes: 60
      category: <ten_store>
      upstream_sp: <ten_sp>
```

### 9.10 Buoc 9: Compile & Test

```bash
# 1. Compile - kiem tra SQL co loi khong
cd dbt_oracle_project
dbt compile

# 2. Chay tests (neu co)
dbt test

# 3. Kiem tra lineage
dbt docs generate
dbt docs serve

# 4. Kiem tra freshness
dbt source freshness

# 5. Chay nhung model moi (tuy chon)
dbt run --select <ten_model_moi>
```

### 9.11 Buoc 10: Code Review & Merge

Xem quy tac git o phan [11. Quy uoc Git](#11-quy-uoc-git).

### 9.12 Checklist Tao Store Moi

- [ ] Phan tich yeu cau va xac dinh store name
- [ ] Tao folder trong staging, intermediate, marts
- [ ] Viet staging models cho moi source table
- [ ] Viet intermediate models (neu can)
- [ ] Viet final fact/dim model
- [ ] Cap nhat schema.yml cho moi layer
- [ ] Them exposures.yml (neu la dau ra chinh)
- [ ] Compile: `dbt compile`
- [ ] Test: `dbt test`
- [ ] Kiem tra lineage graph
- [ ] Tao branch, commit, push, tao MR

---

## 10. Coding Convention

Quy tac viet code thong nhat cho tat ca thanh vien trong team.

### 10.1 Dat ten

#### 10.1.1 Dat ten Model Files

| Loai | Quy tac | Vi du |
|------|---------|-------|
| Staging | `stg_<ten_bang_nguon>.sql` | `stg_pn_thi_hanh_an.sql` |
| Intermediate | `int_<ten_chuc_nang>.sql` | `int_pn_sentence_base.sql` |
| Fact | `fct_<ten_chu_de>.sql` | `fct_pn_sinh_con.sql` |
| Dimension | `dim_<ten_chu_de>.sql` | `dim_pham_nhan.sql` |

**Quy tac them suffix cho bien the:**
- Khong can them suffix `_general` hay `_chuan` trong ten file
- Chi them trong folder name
- Vi du: `stg_pn_thi_hanh_an.sql` (trong folder `_tinh_ngay_het_an_general`)

#### 10.1.2 Dat ten Column

| Loai | Quy tac | Vi du |
|------|---------|-------|
| Primary Key | `<ten>_id` | `pham_nhan_id`, `an_phat_id` |
| Date | `<ten>_date` hoac `<ten>_ngay` | `ngay_bat`, `ngay_het_han` |
| Flag | `is_<trang_thai>` | `is_tu_hinh`, `is_chung_than` |
| Count/Sum | `tong_<noi_dung>` | `tong_ngay_tron`, `tong_giam_nam` |
| Status | `<trang_thai>` | `trang_thai`, `trang_thai_an` |

#### 10.1.3 Dat ten Alias (Oracle Objects)

```sql
{{ config(alias='<PREFIX>_<TEN_BANG_UPPER>_DBT') }}
```

| Layer | Prefix | Vi du |
|-------|--------|-------|
| Staging | `STG_` | `STG_PN_THI_HANH_AN_DBT` |
| Intermediate | `INT_` | `INT_PN_SENTENCE_BASE_DBT` |
| Fact | `FCT_` | `FCT_PN_SINH_CON_DBT` |
| Dimension | `DIM_` | `DIM_PHAM_NHAN_DBT` |

### 10.2 Cau truc Model File

#### 10.2.1 Header Comment (bat buoc)

```sql
{# ============================================================
   MODEL: <ten_file_khong_co_duoi>
   LAYER: <staging|intermediate|marts>
   CATEGORY: <ten_store>
   
   Purpose: <1-2 cau mo ta ngan>
   
   Logic:
   - <buoc 1>
   - <buoc 2>
   
   Dependencies:
   - <ref to parent models>
   
   Upstream SP: <ten_sp_goc> (neu co)
   
   Author: <ten_nhan_vien>
   Created: <YYYY-MM-DD>
   Updated: <YYYY-MM-DD>
   ============================================================ #}
```

#### 10.2.2 Config Block

```sql
{{
    config(
        alias='<ALIAS_DBT>',
        schema='QLPN_REPORTING',
        materialized='view',  -- hoac 'table', 'incremental', 'ephemeral'
        tags=['<layer>', '<store>', '<topic>'],
        meta={
            'owner': 'Reporting Team',
            'category': '<store>',
            'upstream_sp': '<sp_name>'
        }
    )
}}
```

#### 10.2.3 SQL Structure

```sql
-- 1. WITH clauses (CTEs)
WITH 
cte_name_1 AS (
    -- ... CTE 1 content ...
),

cte_name_2 AS (
    -- ... CTE 2 content ...
),

-- ... more CTEs ...

-- 2. Final SELECT
SELECT
    -- Primary key
    id AS column_id,
    
    -- Regular columns
    column_1,
    column_2,
    
    -- Calculated columns
    column_1 * 365 AS total_days,
    
    -- Case statements
    CASE 
        WHEN condition_1 THEN 'A'
        WHEN condition_2 THEN 'B'
        ELSE 'C'
    END AS status,
    
    -- Metadata
    CURRENT_DATE AS ngay_tinh_toan
    
FROM cte_name_2
```

### 10.3 SQL Style Guide

#### 10.3.1 Viet hoa

| Element | Style | Vi du |
|---------|-------|-------|
| SQL Keywords | UPPERCASE | `SELECT`, `FROM`, `WHERE`, `JOIN`, `CASE` |
| Functions | UPPERCASE | `TO_NUMBER`, `TO_CHAR`, `CAST`, `NVL`, `SUM` |
| dbt Jinja | lowercase | `{{ source() }}`, `{{ ref() }}`, `{{ config() }}` |
| Macros | lowercase | `{{ fn_parse_thoi_gian_text() }}` |
| Column names | lowercase | `pham_nhan_id`, `ngay_bat` |
| Table aliases | lowercase | `s` (source), `b` (base), `c` (calc) |

#### 10.3.2 Indentation

```sql
SELECT
    col1,
    col2,
    CASE 
        WHEN condition_1 THEN 'A'
        WHEN condition_2 THEN 'B'
        ELSE 'C'
    END AS status,
    SUM(col3) AS total
FROM table_name
WHERE col4 = 'value'
    AND col5 > 100
GROUP BY
    col1,
    col2,
    CASE 
        WHEN condition_1 THEN 'A'
        WHEN condition_2 THEN 'B'
        ELSE 'C'
    END
```

#### 10.3.3 Join Style

```sql
FROM {{ ref('model_a') }} a
INNER JOIN {{ ref('model_b') }} b
    ON a.id = b.foreign_id
LEFT JOIN {{ ref('model_c') }} c
    ON a.id = c.foreign_id
    AND c.is_active = 1
```

#### 10.3.4 Alias Convention

| Alias | Su dung |
|-------|---------|
| `s` | Source data (trong staging) |
| `b` | Base data (trong intermediate/marts) |
| `c` | Calculated/calc (CTE tinh toan) |
| `r` | Ranked (ket qua ROW_NUMBER) |
| `f` | Final (final CTE) |

### 10.4 Quy tac Comments

| Loai | Vi tri | Vi du |
|------|--------|-------|
| Section | Truoc nhom columns lien quan | `-- An phat goc` |
| Column | Dong cuoi cua select | `an_phat_nam, -- years from text` |
| Complex logic | Trong CASE/WHEN | `CASE WHEN ... END AS status -- complex condition` |

### 10.5 Thuoc tinh Bat buoc

| Thuoc tinh | Mo ta | Vi du |
|------------|-------|-------|
| `alias` | ten object trong Oracle | `STG_PN_THI_HANH_AN_DBT` |
| `schema` | schema destination | `QLPN_REPORTING` |
| `materialized` | kieu materialization | `view`, `table`, `incremental` |
| `tags` | array of tags | `['staging', 'tinh_ngay_het_an_general']` |
| `meta.owner` | nguoi so huu | `Reporting Team` |
| `meta.category` | store/category | `tinh_ngay_het_an_general` |

### 10.6 Thuoc tinh Tuy chon

| Thuoc tinh | Mo ta | Vi du |
|------------|-------|-------|
| `meta.upstream_sp` | SP goc | `SP_TINH_NGAY_HET_AN_GENERAL` |
| `meta.source_table` | bang nguon | `PN_THI_HANH_AN` |
| `meta.sensitivity` | do nhay cam | `high`, `medium`, `low` |

### 10.7 Checklist Code Review

- [ ] File co header comment day du
- [ ] Config block co day du thuoc tinh bat buoc
- [ ] SQL viet theo style guide
- [ ] Khong co hardcoded values (dung vars)
- [ ] Dung `source()` cho bang nguon
- [ ] Dung `ref()` cho model khac
- [ ] Co NULL handling (NVL, COALESCE)
- [ ] Co comments cho logic phuc tap
- [ ] Schema.yml da duoc cap nhat

---

## 11. Quy uoc Git

Quy tac lam viec voi Git cho du an dbt.

### 11.1 Cau truc Branch

```
main (production)
  |
  +-- develop (integration)
        |
        +-- feature/<ten-feature>
        |
        +-- fix/<ten-fix>
        |
        +-- refactor/<ten-refactor>
```

### 11.2 Quy tac dat ten Branch

| Loai | Format | Vi du |
|------|--------|-------|
| Feature moi | `feature/<mota>-<ticket-id>` | `feature/tinh-ngay-het-an-general-123` |
| Bug fix | `fix/<mota>-<ticket-id>` | `fix/sua-loi-parsing-date-456` |
| Refactor | `refactor/<mota>-<ticket-id>` | `refactor/doi-ten-columns-789` |
| Documentation | `docs/<mota>-<ticket-id>` | `docs/viet-huong-dan-su-dung-101` |

**Quy tac:**
- Viet thuong, noi boi dau `-`
- De hiểu, co nghia
- Co ticket ID neu co

### 11.3 Quy tac Commit

#### 11.3.1 Message Format

```
<type>(<scope>): <short description>

[optional body]

[optional footer]
```

| Type | Mo ta | Vi du |
|------|-------|-------|
| `feat` | Tinh nang moi | `feat(staging): them stg_pn_thi_hanh_an` |
| `fix` | Sua loi | `fix(intermediate): sua logic tinh ngay` |
| `refactor` | Refactor code | `refactor(marts): toi uu query` |
| `docs` | Document | `docs: cap nhat README` |
| `test` | Test | `test: them test cho staging` |
| `chore` | Task khac | `chore: update package` |

#### 11.3.2 Vi du Commit Messages

```
feat(staging): them stg_pn_thi_hanh_an cho store general

Them staging model moi:
- Doc tu bang PN_THI_HANH_AN
- Parse text thanh so (nam, thang, ngay)
- Dung macro fn_parse_thoi_gian_text

Fix #123
```

```
fix(marts): sua loi tinh ngay het han khi ra trai

- Khi da_ra_trai = 1, ngay_het_han = ngay_ra_trai
- Khong tinh toan nhu truoc

Fix #456
```

```
refactor(intermediate): doi ten cot tu ngay_bat sang ngay_bat_date

- Cap nhat tat ca refs
- Cap nhat schema.yml

Refs #789
```

### 11.4 Khi nao duoc Commit

#### 11.4.1 DUOC phep commit

| Tinh trang | Mo ta |
|------------|-------|
| **Compile thanh cong** | `dbt compile` chay khong loi |
| **Co test** | Neu co test, it nhat compile duoc |
| **Co message ro rang** | Commit message mo ta duoc da lam |
| **Hoan thanh 1 don vi** | 1 staging model, 1 intermediate, 1 marts |

#### 11.4.2 KHONG duoc commit

| Tinh trang | Ly do |
|------------|-------|
| Code chua compile | Co the co loi syntax |
| `dbt compile` co loi | Phai sua truoc |
| Chi la "WIP", "todo" | Commit khi xong |
| Code tam thoi | Xoa code thua truoc khi commit |

### 11.5 Khi nao duoc Push len Remote

#### 11.5.1 DUOC phep push

| Tinh trang | Mo ta |
|------------|-------|
| Da commit | Co commit message ro rang |
| Branch dung format | `feature/`, `fix/`, `refactor/` |
| Co merge target | Biết se merge vao branch nao |

#### 11.5.2 KHUYEN KHICH push

Push khi:
- Da hoan thanh 1 tinh nang nho (staging model)
- Da test xong locally
- Can code review tu team

### 11.6 Khi nao duoc Tao Merge Request (MR)

#### 11.6.1 Tao MR khi

| Tinh trang | Mo ta |
|------------|-------|
| **Xong 1 store** | Da co staging + intermediate + marts |
| **Xong 1 tinh nang** | Co the deploy duoc |
| **Qua review** | Can code review bat buoc |
| **San sang prod** | Da test, da review, merge vao develop |

#### 11.6.2 MR Template

```markdown
## Summary
<Mo ta tong quan what changed>

## Changes
- <Thay doi 1>
- <Thay doi 2>
- <Thay doi 3>

## Type of Change
- [ ] Feature
- [ ] Bug fix
- [ ] Refactor
- [ ] Documentation

## Testing
- [ ] dbt compile thanh cong
- [ ] dbt test passed (neu co)
- [ ] Kiem tra ket qua locally

## Checklist
- [ ] Code theo coding convention
- [ ] Co documentation trong schema.yml
- [ ] Khong co hardcoded values
- [ ] Dung source() cho nguon, ref() cho models

## Related Issues
Closes #<ticket-id>
```

### 11.7 Quy trinh Merge

```
1. Tao branch tu develop
   feature/tinh-ngay-het-an-general-123
   
2. Viet code, commit thuong xuyen
   git add .
   git commit -m "feat(staging): them stg_..."
   
3. Push len remote
   git push -u origin feature/tinh-ngay-het-an-general-123
   
4. Tao MR/Merge Request
   - Target: develop
   - Fill MR template
   - Assign reviewer
   
5. Reviewer review code
   - Comment neu can sua
   - Approve neu OK
   
6. Merge MR
   - Squash and merge vao develop
   - Xoa branch sau khi merge
```

### 11.8 Checklist Truoc Khi Tao MR

- [ ] `dbt compile` thanh cong
- [ ] `dbt test` passed (neu co test)
- [ ] Code follow coding convention
- [ ] Schema.yml da cap nhat
- [ ] Commit messages ro rang
- [ ] Khong co conflicts voi develop
- [ ] MR description day du

---

## 12. Checklist Trien khai

### Phase 1: Setup (Tuan 1)

- [ ] Tao `sources.yml` voi tat ca source tables
- [ ] Cau hinh quyen SELECT tren cac bang nguon
- [ ] Tao synonym cho de truy cap
- [ ] Thoa thuan voi team dev ve schema frozen/mutable

### Phase 2: Staging Layer (Tuan 2)

- [ ] Tao staging models cho moi source table
- [ ] Dinh nghia schema.yml cho moi staging model
- [ ] Them tests cho staging models
- [ ] Verify lineage tu source -> staging

### Phase 3: Business Logic (Tuan 3-4)

- [ ] Tao intermediate models
- [ ] Tao final fact/dim tables (marts)
- [ ] Them exposures.yml
- [ ] So sanh ket qua voi SP goc

### Phase 4: Governance (Tuan 5)

- [ ] Setup CI/CD cho dbt
- [ ] Cau hinh dbt Cloud / Airflow schedule
- [ ] Tao Slack alert cho test failures
- [ ] Document runbook cho incidents

### Checklist hang ngay

- [ ] Kiem tra dbt test results
- [ ] Kiem tra source freshness warnings
- [ ] Monitor dbt run duration
- [ ] Review data quality metrics

---

## Phu luc: Cau truc hoan chinh

```
dbt_oracle_project/
|-- dbt_project.yml
|-- profiles.yml
|-- packages.yml
|-- README.md
|-- BEST_PRACTICES.md                    <- File nay
|
|-- macros/
|   |-- parse_utils.sql
|
|-- models/
|   |-- sources.yml                      <- Dinh nghia nguon chia se
|   |-- exposures.yml                    <- Dinh nghia outputs
|   |
|   |-- staging/                         <- Lop buffer
|   |   |-- schema.yml
|   |   |
|   |   |-- _tinh_ngay_het_an_general/   <- Store GENERAL
|   |   |   |-- stg_pn_thi_hanh_an.sql
|   |   |   |-- stg_tron_trais.sql
|   |   |   |-- stg_tam_dinh_chis.sql
|   |   |   |-- stg_hoan_thi_hanh_ans.sql
|   |   |   |-- stg_giam_thoi_hans.sql
|   |   |   |-- stg_pn_ket_thuc_ra_train.sql
|   |   |
|   |   |-- _tinh_ngay_het_an_chuan/     <- Store CHUAN
|   |       |-- stg_pn_thi_hanh_an_chuan.sql
|   |       |-- stg_giam_thoi_hans_chuan.sql
|   |       |-- stg_pn_ket_thuc_ra_train_chuan.sql
|   |
|   |-- intermediate/                    <- Logic trung gian
|   |   |-- schema.yml
|   |   |
|   |   |-- _tinh_ngay_het_an_general/
|   |   |   |-- int_pn_sentence_base.sql
|   |   |   |-- int_pn_sentence_adjustments.sql
|   |   |
|   |   |-- _tinh_ngay_het_an_chuan/
|   |       |-- int_pn_sentence_base_chuan.sql
|   |
|   |-- marts/                           <- Final outputs
|   |   |-- schema.yml
|   |   |
|   |   |-- _tinh_ngay_het_an_general/
|   |   |   |-- fct_pn_sinh_con.sql
|   |   |
|   |   |-- _tinh_ngay_het_an_chuan/
|   |       |-- fct_pn_sinh_con_chuan.sql
|   |
|   |-- reports/                         <- Ad-hoc reports
|
|-- tests/
|   |-- generic/
|   |-- singular/
|
|-- docs/
```

---

*Bai viet nay tong hop best practices cho dbt project khi Reporting Team tach roi voi Team Dev OLTP.*
*Ngay cap nhat: 06/05/2026*

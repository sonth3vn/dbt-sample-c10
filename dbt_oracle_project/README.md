# DBT Project: QLPN Oracle Database

## Muc tieu

Chuyen doi cac stored procedures tinh toan an phat thanh dbt models de quan ly code SQL tot hon.

**Cac SP duoc migrate:**
- `SP_TINH_NGAY_HET_AN_GENERAL` → `fct_pn_sinh_con`
- `SP_TINH_NGAY_HET_AN_CHUAN` → `fct_pn_sinh_con_chuan`

## Best Practices duoc ap dung

Du an tuan thu best practices cho **Reporting Team tach roi voi Team Dev OLTP**:

1. **Sources nhu API** - Dung `source()` thay vi hardcode table names
2. **Staging Layer** - Buffer layer bao ve khi team dev thay doi schema
3. **Phan tach Ownership** - Schema rieng cho reporting (QLPN_REPORTING)
4. **Exposures** - Dinh nghia dau ra cho downstream consumers
5. **Testing o source level** - Phat hien thay doi som

Xem chi tiet: [BEST_PRACTICES.md](./BEST_PRACTICES.md)

## Cau truc du an

```
dbt_oracle_project/
|-- dbt_project.yml              # Cau hinh project + vars
|-- profiles.yml                 # Cau hinh ket noi database
|-- packages.yml                 # External packages (dbt_utils)
|-- README.md                   # File nay
|-- BEST_PRACTICES.md           # Best practices documentation
|
|-- macros/                      # Macros (ham tai su dung)
|   |-- parse_utils.sql         # fn_parse_thoi_gian_text
|
|-- models/
|   |-- sources.yml             # Dinh nghia source tables (OLTP)
|   |-- exposures.yml           # Dinh nghia outputs/endpoints
|   |
|   |-- staging/                # Lop staging - buffer layer
|   |   |-- schema.yml          # Documentation + tests
|   |   |
|   |   |-- _tinh_ngay_het_an_general/   # Staging cho GENERAL
|   |   |   |-- stg_pn_thi_hanh_an.sql
|   |   |   |-- stg_tron_trais.sql
|   |   |   |-- stg_tam_dinh_chis.sql
|   |   |   |-- stg_hoan_thi_hanh_ans.sql
|   |   |   |-- stg_giam_thoi_hans.sql
|   |   |   |-- stg_pn_ket_thuc_ra_train.sql
|   |   |
|   |   |-- _tinh_ngay_het_an_chuan/     # Staging cho CHUAN
|   |       |-- stg_pn_thi_hanh_an_chuan.sql
|   |       |-- stg_giam_thoi_hans_chuan.sql
|   |       |-- stg_pn_ket_thuc_ra_train_chuan.sql
|   |
|   |-- intermediate/            # Lop trung gian - business logic
|   |   |-- schema.yml
|   |   |
|   |   |-- _tinh_ngay_het_an_general/
|   |   |   |-- int_pn_sentence_base.sql
|   |   |   |-- int_pn_sentence_adjustments.sql
|   |   |
|   |   |-- _tinh_ngay_het_an_chuan/
|   |       |-- int_pn_sentence_base_chuan.sql
|   |
|   |-- marts/                  # Lop cuoi - fact/dim tables
|   |   |-- schema.yml
|   |   |
|   |   |-- _tinh_ngay_het_an_general/
|   |   |   |-- fct_pn_sinh_con.sql
|   |   |
|   |   |-- _tinh_ngay_het_an_chuan/
|   |       |-- fct_pn_sinh_con_chuan.sql
|   |
|   |-- reports/                # Ad-hoc reports (optional)
|
|-- tests/
|   |-- generic/               # Generic tests
|   |-- singular/             # Singular tests
|
|-- docs/
|
|-- logs/
|
|-- target/
|
|-- dbt_packages/
|
|-- packages.lock.yml
|
|-- .gitignore
|-- .user.yml
```

## Ownership Model

```
+---------------------------------------------------------------------+
|                        TEAM DEV (OLTP)                              |
|                                                                     |
|  Tables: QLPN schema                                               |
|     - PN_THI_HANH_AN                                               |
|     - GIAM_THOI_HANS                                               |
|     - PN_KET_THUC_RA_TRAIS                                         |
|                                                                     |
|  Business Logic: SPs, Triggers, Constraints                        |
|                                                                     |
|  Owner: Team Dev OLTP                                               |
|  Permission: SELECT only cho Reporting Team                          |
+---------------------------------------------------------------------+
                              | SELECT only
                              v
+---------------------------------------------------------------------+
|                      REPORTING TEAM (dbt)                           |
|                                                                     |
|  models/                                                           |
|     |-- sources.yml -> Dinh nghia nguon (khong so huu)             |
|     |-- staging/ -> Buffer layer (bao ve khi schema thay doi)       |
|     |-- intermediate/ -> Business logic trung gian                    |
|     |-- marts/ -> Final fact tables                                  |
|                                                                     |
|  Schema: QLPN_REPORTING (OWN hoan toan)                            |
|     - *_DBT suffix                                                 |
|     - Khong conflict voi team dev                                   |
|                                                                     |
|  Owner: Reporting Team                                              |
|  Permission: Full control                                            |
+---------------------------------------------------------------------+
```

## Data Flow

```
+---------------------------------------------------------------------+
|                        SOURCE LAYER (OLTP)                          |
|  PN_THI_HANH_AN | GIAM_THOI_HANS | PN_KET_THUC_RA_TRAIS | ...    |
+--------------------------------+-----------------------------------+
                                 | source()
                                 v
+---------------------------------------------------------------------+
|                        STAGING LAYER                                |
|                                                                     |
|  _tinh_ngay_het_an_general/     |  _tinh_ngay_het_an_chuan/      |
|  |-- stg_pn_thi_hanh_an        |  |-- stg_pn_thi_hanh_an_chuan   |
|  |-- stg_giam_thoi_hans       |  |-- stg_giam_thoi_hans_chuan   |
|  |-- stg_pn_ket_thuc...       |  |-- stg_pn_ket_thuc..._chuan  |
|                                                                     |
|  Buffer layer - khi source thay doi, chi sua staging                |
+--------------------------------+-----------------------------------+
                                 | ref()
                                 v
+---------------------------------------------------------------------+
|                      INTERMEDIATE LAYER                             |
|                                                                     |
|  _tinh_ngay_het_an_general/     |  _tinh_ngay_het_an_chuan/      |
|  |-- int_pn_sentence_base      |  |-- int_pn_sentence_base_chuan |
|  |-- int_pn_sentence_...      |                                  |
|                                                                     |
|  Business logic trung gian - join, aggregate                         |
+--------------------------------+-----------------------------------+
                                 | ref()
                                 v
+---------------------------------------------------------------------+
|                        MARTS LAYER                                  |
|                                                                     |
|  _tinh_ngay_het_an_general/     |  _tinh_ngay_het_an_chuan/      |
|  |-- fct_pn_sinh_con           |  |-- fct_pn_sinh_con_chuan      |
|                                                                     |
|  Final outputs - cho bao cao va end users                          |
+---------------------------------------------------------------------+
```

## Cac bang nguon (Source Tables)

| Table | Mo ta | Owner |
|-------|-------|-------|
| `PN_THI_HANH_AN` | Thi hanh an - thong tin an phat | Team Dev |
| `PN_LAI_LICHS` | Ho so pham nhan | Team Dev |
| `PN_KET_THUC_RA_TRAIS` | Ket thuc ra trai | Team Dev |
| `TRON_TRAIS` | Tron trai (chi GENERAL) | Team Dev |
| `TAM_DINH_CHIS` | Tam dinh chi (chi GENERAL) | Team Dev |
| `HOAN_THI_HANH_ANS` | Hoan thi hanh an (chi GENERAL) | Team Dev |
| `GIAM_THOI_HANS` | Giam thoi han | Team Dev |
| `DIM_DATETIME` | Bang chieu ngay | Team Dev |

## Chay dbt

```bash
# Navigate to project
cd dbt_oracle_project

# Install dependencies
dbt deps

# Compile (khong apply vao DB)
dbt compile

# Run models
dbt run

# Run tests
dbt test

# Check source freshness
dbt source freshness

# Generate documentation
dbt docs generate

# Serve documentation locally
dbt docs serve
```

## Variables

| Variable | Default | Mo ta |
|----------|---------|-------|
| `source_schema` | `QLPN` | Schema nguon tu team dev |
| `source_database` | `PDB1` | Database nguon |
| `target_schema` | `QLPN_REPORTING` | Schema cho objects do dbt tao |
| `owner_team` | `Reporting Team` | Team so huu |
| `freshness_warn_after` | `12` | Hours truoc khi canh bao |
| `freshness_error_after` | `24` | Hours truoc khi loi |

## Luu y quan trong

1. **Sources nhu API**: Luon dung `source()` thay vi direct table reference
2. **Schema rieng**: Objects cua dbt duoc tao trong `QLPN_REPORTING` (khong conflict voi `QLPN`)
3. **Suffix convention**: Models co suffix `_DBT` de tranh trung voi objects goc
4. **Staging buffer**: Khi team dev thay doi schema, chi can sua staging models
5. **Thoa thuan**: Schema `QLPN` la "frozen" - thong bao 30 ngay truoc khi thay doi

## So sanh SP vs dbt

| Tieu chi | Stored Procedure | dbt Model |
|----------|------------------|-----------|
| Testing | Kho test | De test voi dbt |
| Documentation | Tach roi | Tich hop trong schema.yml |
| Version control | Kho theo doi | De dang voi git |
| Reusability | Han che | Cao voi refs() |
| Execution | Real-time | Batch/Scheduled |
| Lineage | Khong co | Co (DAG) |
| Freshness monitoring | Khong | Co |

## TODO

- [ ] Them unit tests cho cac macros
- [ ] Kiem tra regex compatibility voi dbt_utils
- [ ] Them data quality tests
- [ ] Tao seeds cho test data
- [ ] Them incremental models neu can performance
- [ ] Setup CI/CD pipeline
- [ ] Cau hinh dbt Cloud schedule

---

*Bai viet nay duoc viet dua tren qua trinh chuyen doi SP sang dbt.*
*Ngay cap nhat: 06/05/2026*

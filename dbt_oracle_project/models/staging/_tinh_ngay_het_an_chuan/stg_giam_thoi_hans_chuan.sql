{# ============================================================
   MODEL: stg_giam_thoi_hans_chuan
   LAYER: staging
   CATEGORY: chuan
   
   Purpose: Staging model for GIAM_THOI_HANS (Sentence Reduction Records)
   
   Chu y:
   - Dung MUC_GIAM_ID format (NNTTDD) thay vi text parsing
   
   Dependencies:
   - Source: qlpn_source.GIAM_THOI_HANS
   ============================================================ #}

{{
    config(
        alias='STG_GIAM_THOI_HANS_CHUAN_DBT',
        materialized='view',
        tags=['staging', 'tinh_ngay_het_an_chuan', 'reduction'],
        meta={
            'owner': 'Reporting Team',
            'category': 'tinh_ngay_het_an_chuan',
            'source_table': 'GIAM_THOI_HANS',
            'variant': 'chuan'
        }
    )
}}

WITH source_data AS (
    SELECT
        ID,
        PHAM_NHAN_ID AS pham_nhan_id,
        SO_QUYET_DINH AS so_quyet_dinh,
        NGAY_QUYET_DINH AS ngay_quyet_dinh,
        DA_GIAM AS thoigian_giam,
        MUC_GIAM_ID,
        CREATION_TIME
    FROM {{ source('qlpn_source', 'GIAM_THOI_HANS') }}
    WHERE NVL(IS_DELETED, 0) = 0
),

parsed AS (
    SELECT
        ID,
        pham_nhan_id,
        so_quyet_dinh,
        ngay_quyet_dinh,
        thoigian_giam,
        MUC_GIAM_ID,
        
        -- Parse MUC_GIAM_ID format: NNTTDD (6 digits)
        TO_NUMBER(SUBSTR(LPAD(TO_CHAR(MUC_GIAM_ID), 6, '0'), 1, 2)) AS giam_nam,
        TO_NUMBER(SUBSTR(LPAD(TO_CHAR(MUC_GIAM_ID), 6, '0'), 3, 2)) AS giam_thang,
        TO_NUMBER(SUBSTR(LPAD(TO_CHAR(MUC_GIAM_ID), 6, '0'), 5, 2)) AS giam_ngay,
        
        CREATION_TIME
    FROM source_data
),

normalized AS (
    SELECT
        p.*,
        -- Normalize: 30 ngay = 1 thang, 12 thang = 1 nam
        (p.giam_nam + TRUNC((p.giam_thang + TRUNC(p.giam_ngay / 30)) / 12)) AS tong_giam_nam_chuan,
        MOD((p.giam_thang + TRUNC(p.giam_ngay / 30)), 12) AS tong_giam_thang_chuan,
        MOD(p.giam_ngay, 30) AS tong_giam_ngay_chuan
    FROM parsed p
)

SELECT
    pham_nhan_id,
    SUM(tong_giam_nam_chuan) AS tong_giam_nam,
    SUM(tong_giam_thang_chuan) AS tong_giam_thang,
    SUM(tong_giam_ngay_chuan) AS tong_giam_ngay,
    COUNT(*) AS so_lan_giam,
    MIN(ngay_quyet_dinh) AS ngay_giam_dau_tien,
    MAX(ngay_quyet_dinh) AS ngay_giam_cuoi,
    LISTAGG(so_quyet_dinh, ', ') WITHIN GROUP (ORDER BY ngay_quyet_dinh) AS danh_sach_quyet_dinh
FROM normalized
GROUP BY pham_nhan_id

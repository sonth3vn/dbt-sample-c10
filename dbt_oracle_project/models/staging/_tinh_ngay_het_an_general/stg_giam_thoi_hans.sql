{# ============================================================
   MODEL: stg_giam_thoi_hans
   LAYER: staging
   CATEGORY: general
   
   Purpose: Staging model for GIAM_THOI_HANS (Sentence Reduction Records)
   
   **Chức năng:**
   - Tổng hợp giảm án theo phạm nhân
   - Parse DA_GIAM text thành năm/tháng/ngày
   - Danh sách quyết định giảm án
   
   **Dependencies:**
   - Source: qlpn_source.GIAM_THOI_HANS
   
   **Macro sử dụng:** fn_parse_thoi_gian_text
   ============================================================ #}

{{
    config(
        alias='STG_GIAM_THOI_HANS_DBT',
        materialized='view',
        tags=['staging', 'tinh_ngay_het_an_general', 'reduction'],
        meta={
            'owner': 'Reporting Team',
            'category': 'tinh_ngay_het_an_general',
            'source_table': 'GIAM_THOI_HANS'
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
        
        -- Parse thoigian_giam text (matching original FN_PARSE_THOI_GIAN_TEXT)
        -- Only parse if not "Không" or "0"
        CASE 
            WHEN thoigian_giam IS NULL OR LOWER(thoigian_giam) IN ('không', '0', '') THEN 0
            ELSE {{ fn_parse_thoi_gian_text('thoigian_giam', 'nam') }}
        END AS giam_nam,
        CASE 
            WHEN thoigian_giam IS NULL OR LOWER(thoigian_giam) IN ('không', '0', '') THEN 0
            ELSE {{ fn_parse_thoi_gian_text('thoigian_giam', 'thang') }}
        END AS giam_thang,
        CASE 
            WHEN thoigian_giam IS NULL OR LOWER(thoigian_giam) IN ('không', '0', '') THEN 0
            ELSE {{ fn_parse_thoi_gian_text('thoigian_giam', 'ngay') }}
        END AS giam_ngay,
        
        CREATION_TIME
    FROM source_data
)

SELECT
    pham_nhan_id,
    SUM(giam_nam) AS tong_giam_nam,
    SUM(giam_thang) AS tong_giam_thang,
    SUM(giam_ngay) AS tong_giam_ngay,
    COUNT(*) AS so_lan_giam,
    MIN(ngay_quyet_dinh) AS ngay_giam_dau_tien,
    MAX(ngay_quyet_dinh) AS ngay_giam_cuoi,
    LISTAGG(so_quyet_dinh, ', ') WITHIN GROUP (ORDER BY ngay_quyet_dinh) AS danh_sach_quyet_dinh
FROM parsed
GROUP BY pham_nhan_id

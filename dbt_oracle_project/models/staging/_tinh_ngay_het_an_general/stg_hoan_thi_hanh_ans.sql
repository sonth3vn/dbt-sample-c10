{# ============================================================
   MODEL: stg_hoan_thi_hanh_ans
   LAYER: staging
   CATEGORY: general
   
   Purpose: Staging model for HOAN_THI_HANH_ANS (Postponement Records)
   
   **Chức năng:**
   - Tổng hợp số lần hoãn theo phạm nhân
   - Tính tổng số ngày hoãn
   
   **Dependencies:**
   - Source: qlpn_source.HOAN_THI_HANH_ANS
   
   **Lưu ý:** Chỉ dùng trong GENERAL
   ============================================================ #}

{{
    config(
        alias='STG_HOAN_THI_HANH_ANS_DBT',
        materialized='view',
        tags=['staging', 'tinh_ngay_het_an_general', 'postponement'],
        meta={
            'owner': 'Reporting Team',
            'category': 'tinh_ngay_het_an_general',
            'source_table': 'HOAN_THI_HANH_ANS'
        }
    )
}}

WITH source_data AS (
    SELECT
        ID,
        PHAM_NHAN_ID,
        NGAY_HOAN,
        NGAY_THI_HANH_AN,
        CREATION_TIME
    FROM {{ source('qlpn_source', 'HOAN_THI_HANH_ANS') }}
    WHERE NVL(IS_DELETED, 0) = 0
      AND NGAY_HOAN IS NOT NULL
      AND NGAY_THI_HANH_AN IS NOT NULL
),

calculated_days AS (
    SELECT
        PHAM_NHAN_ID AS pham_nhan_id,
        -- Days postponed = (thi_hanh - hoan) + 1 (handle TIMESTAMP conversion)
        FLOOR(CAST(NGAY_THI_HANH_AN AS DATE) - CAST(NGAY_HOAN AS DATE)) + 1 AS ngay_hoan
    FROM source_data
)

SELECT
    pham_nhan_id,
    SUM(ngay_hoan) AS tong_ngay_hoan,
    COUNT(*) AS so_lan_hoan
FROM calculated_days
GROUP BY pham_nhan_id

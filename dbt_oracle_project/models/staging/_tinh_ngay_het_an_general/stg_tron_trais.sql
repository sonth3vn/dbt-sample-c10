{# ============================================================
   MODEL: stg_tron_trais
   LAYER: staging
   CATEGORY: general
   
   Purpose: Staging model for TRON_TRAIS (Escape Records)
   
   **Chức năng:**
   - Tổng hợp số lần trốn trại theo phạm nhân
   - Tính tổng số ngày trốn trại
   
   **Dependencies:**
   - Source: qlpn_source.TRON_TRAIS
   
   **Lưu ý:** Chỉ dùng trong GENERAL (không dùng trong CHUAN)
   ============================================================ #}

{{
    config(
        alias='STG_TRON_TRAIS_DBT',
        materialized='view',
        tags=['staging', 'tinh_ngay_het_an_general', 'escape'],
        meta={
            'owner': 'Reporting Team',
            'category': 'tinh_ngay_het_an_general',
            'source_table': 'TRON_TRAIS'
        }
    )
}}

WITH source_data AS (
    SELECT
        ID,
        PHAM_NHAN_ID,
        NGAY_TRON,
        NGAY_BAT_LAI,
        CREATION_TIME
    FROM {{ source('qlpn_source', 'TRON_TRAIS') }}
    WHERE NVL(IS_DELETED, 0) = 0
      AND NGAY_TRON IS NOT NULL
      AND NGAY_BAT_LAI IS NOT NULL
)

SELECT
    PHAM_NHAN_ID AS pham_nhan_id,
    SUM(FLOOR(CAST(NGAY_BAT_LAI AS DATE) - CAST(NGAY_TRON AS DATE)) + 1) AS tong_ngay_tron,
    COUNT(*) AS so_lan_tron,
    MIN(CAST(NGAY_TRON AS DATE)) AS ngay_tron_dau_tien,
    MAX(CAST(NGAY_BAT_LAI AS DATE)) AS ngay_bat_lai_cuoi
FROM source_data
GROUP BY PHAM_NHAN_ID

{# ============================================================
   MODEL: stg_tam_dinh_chis
   LAYER: staging
   CATEGORY: general
   
   Purpose: Staging model for TAM_DINH_CHIS (Temporary Suspension)
   
   **Chức năng:**
   - Tổng hợp số lần tạm đình chỉ theo phạm nhân
   - Tính tổng số ngày tạm đình chỉ
   
   **Dependencies:**
   - Source: qlpn_source.TAM_DINH_CHIS
   
   **Lưu ý:** Chỉ dùng trong GENERAL
   ============================================================ #}

{{
    config(
        alias='STG_TAM_DINH_CHIS_DBT',
        materialized='view',
        tags=['staging', 'tinh_ngay_het_an_general', 'suspension'],
        meta={
            'owner': 'Reporting Team',
            'category': 'tinh_ngay_het_an_general',
            'source_table': 'TAM_DINH_CHIS'
        }
    )
}}

WITH source_data AS (
    SELECT
        ID,
        PHAM_NHAN_ID,
        TU_NGAY,
        NGAY_LAI,
        CREATION_TIME
    FROM {{ source('qlpn_source', 'TAM_DINH_CHIS') }}
    WHERE NVL(IS_DELETED, 0) = 0
      AND TU_NGAY IS NOT NULL
      AND NGAY_LAI IS NOT NULL
)

SELECT
    PHAM_NHAN_ID AS pham_nhan_id,
    SUM(TRUNC(CAST(NGAY_LAI AS DATE)) - TRUNC(CAST(TU_NGAY AS DATE)) + 1) AS tong_ngay_tdc,
    COUNT(*) AS so_lan_tdc,
    MIN(CAST(TU_NGAY AS DATE)) AS ngay_tdc_dau_tien,
    MAX(CAST(NGAY_LAI AS DATE)) AS ngay_tdc_cuoi
FROM source_data
GROUP BY PHAM_NHAN_ID

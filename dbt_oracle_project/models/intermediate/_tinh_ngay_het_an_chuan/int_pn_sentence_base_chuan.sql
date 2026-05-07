{# ============================================================
   MODEL: int_pn_sentence_base_chuan
   LAYER: intermediate
   CATEGORY: chuan
   
   Purpose: Intermediate model - base sentence calculation for CHUAN
   
   **Logic:**
   1. Join sentence info với release date
   2. Check if released → special case
   3. Calculate raw sentence sau khi giảm
   4. Subtract temporary detentions
   
   **Dependencies:**
   - stg_pn_thi_hanh_an_chuan
   - stg_pn_ket_thuc_ra_train_chuan
   - stg_giam_thoi_hans_chuan
   
   **Upstream SP:** SP_TINH_NGAY_HET_AN_CHUAN
   ============================================================ #}

{{
    config(
        alias='INT_PN_SENTENCE_BASE_CHUAN_DBT',
        materialized='view',
        tags=['intermediate', 'tinh_ngay_het_an_chuan', 'sentence'],
        meta={
            'owner': 'Reporting Team',
            'category': 'tinh_ngay_het_an_chuan',
            'upstream_sp': 'SP_TINH_NGAY_HET_AN_CHUAN',
            'variant': 'chuan'
        }
    )
}}

WITH sentence_base AS (
    SELECT
        s.pham_nhan_id,
        s.ngay_bat,
        s.an_phat_text,
        s.an_phat_nam,
        s.an_phat_thang,
        s.an_phat_ngay,
        s.is_tu_hinh,
        s.is_chung_than,
        s.tam_giam_nam,
        s.tam_giam_thang,
        s.tam_giam_ngay,
        s.tam_giu_nam,
        s.tam_giu_thang,
        s.tam_giu_ngay,
        s.o_truoc_nam,
        s.o_truoc_thang,
        s.o_truoc_ngay,
        r.ngay_tha,
        r.ngay_tha_112,
        CASE WHEN r.pham_nhan_id IS NOT NULL THEN 1 ELSE 0 END AS da_ra_trai
    FROM {{ ref('stg_pn_thi_hanh_an_chuan') }} s
    LEFT JOIN {{ ref('stg_pn_ket_thuc_ra_train_chuan') }} r
        ON s.pham_nhan_id = r.pham_nhan_id
),

reduction_summary AS (
    SELECT
        pham_nhan_id,
        NVL(tong_giam_nam, 0) AS giam_nam,
        NVL(tong_giam_thang, 0) AS giam_thang,
        NVL(tong_giam_ngay, 0) AS giam_ngay,
        so_lan_giam
    FROM {{ ref('stg_giam_thoi_hans_chuan') }}
),

combined AS (
    SELECT
        b.pham_nhan_id,
        b.ngay_bat,
        b.an_phat_text,
        b.an_phat_nam,
        b.an_phat_thang,
        b.an_phat_ngay,
        b.is_tu_hinh,
        b.is_chung_than,
        b.da_ra_trai,
        b.ngay_tha,
        b.ngay_tha_112,
        
        b.tam_giam_nam,
        b.tam_giam_thang,
        b.tam_giam_ngay,
        b.tam_giu_nam,
        b.tam_giu_thang,
        b.tam_giu_ngay,
        b.o_truoc_nam,
        b.o_truoc_thang,
        b.o_truoc_ngay,
        
        NVL(r.giam_nam, 0) AS giam_tu_bang_nam,
        NVL(r.giam_thang, 0) AS giam_tu_bang_thang,
        NVL(r.giam_ngay, 0) AS giam_tu_bang_ngay,
        NVL(r.so_lan_giam, 0) AS so_lan_giam,
        
        (NVL(b.tam_giam_nam, 0) + NVL(b.tam_giu_nam, 0) + NVL(b.o_truoc_nam, 0)) AS tong_tam_giam_nam,
        (NVL(b.tam_giam_thang, 0) + NVL(b.tam_giu_thang, 0) + NVL(b.o_truoc_thang, 0)) AS tong_tam_giam_thang,
        (NVL(b.tam_giam_ngay, 0) + NVL(b.tam_giu_ngay, 0) + NVL(b.o_truoc_ngay, 0)) AS tong_tam_giam_ngay,
        
        (NVL(r.giam_nam, 0) + NVL(b.tam_giam_nam, 0) + NVL(b.tam_giu_nam, 0) + NVL(b.o_truoc_nam, 0)) AS tong_giam_all_nam,
        (NVL(r.giam_thang, 0) + NVL(b.tam_giam_thang, 0) + NVL(b.tam_giu_thang, 0) + NVL(b.o_truoc_thang, 0)) AS tong_giam_all_thang,
        (NVL(r.giam_ngay, 0) + NVL(b.tam_giam_ngay, 0) + NVL(b.tam_giu_ngay, 0) + NVL(b.o_truoc_ngay, 0)) AS tong_giam_all_ngay
        
    FROM sentence_base b
    LEFT JOIN reduction_summary r
        ON b.pham_nhan_id = r.pham_nhan_id
)

SELECT
    pham_nhan_id,
    ngay_bat,
    an_phat_text,
    an_phat_nam,
    an_phat_thang,
    an_phat_ngay,
    is_tu_hinh,
    is_chung_than,
    da_ra_trai,
    ngay_tha,
    ngay_tha_112,
    tam_giam_nam,
    tam_giam_thang,
    tam_giam_ngay,
    tam_giu_nam,
    tam_giu_thang,
    tam_giu_ngay,
    o_truoc_nam,
    o_truoc_thang,
    o_truoc_ngay,
    giam_tu_bang_nam,
    giam_tu_bang_thang,
    giam_tu_bang_ngay,
    tong_tam_giam_nam,
    tong_tam_giam_thang,
    tong_tam_giam_ngay,
    tong_giam_all_nam,
    tong_giam_all_thang,
    tong_giam_all_ngay,
    so_lan_giam
FROM combined

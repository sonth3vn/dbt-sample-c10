{# ============================================================
   MODEL: int_pn_sentence_adjustments
   LAYER: intermediate
   CATEGORY: general
   
   Purpose: Intermediate model với tất cả sentence adjustments
   
   **Chức năng:**
   - Join từ int_pn_sentence_base
   - Join với stg_giam_thoi_hans (giảm án)
   - Join với stg_tron_trais (trốn trại)
   - Join với stg_tam_dinh_chis (tạm đình chỉ)
   - Join với stg_hoan_thi_hanh_ans (hoãn)
   
   **Dependencies:**
   - int_pn_sentence_base
   - stg_giam_thoi_hans
   - stg_tron_trais
   - stg_tam_dinh_chis
   - stg_hoan_thi_hanh_ans
   
   **Upstream SP:** SP_TINH_NGAY_HET_AN_GENERAL
   ============================================================ #}

{{
    config(
        alias='INT_PN_SENTENCE_ADJUSTMENTS_DBT',
        materialized='view',
        tags=['intermediate', 'tinh_ngay_het_an_general', 'sentence', 'adjustments'],
        meta={
            'owner': 'Reporting Team',
            'category': 'tinh_ngay_het_an_general',
            'upstream_sp': 'SP_TINH_NGAY_HET_AN_GENERAL'
        }
    )
}}

SELECT
    b.pham_nhan_id,
    b.ngay_bat_112,
    b.ngay_bat,
    
    -- Án phạt gốc
    COALESCE(b.an_phat_nam, 0) AS an_phat_nam,
    COALESCE(b.an_phat_thang, 0) AS an_phat_thang,
    COALESCE(b.an_phat_ngay, 0) AS an_phat_ngay,
    
    -- Special sentences
    b.is_chung_than,
    b.is_tu_hinh,
    
    -- Giảm án: Tạm giam (from base)
    COALESCE(b.tam_giam_nam, 0) AS nam_tam_giam,
    COALESCE(b.tam_giam_thang, 0) AS thang_tam_giam,
    COALESCE(b.tam_giam_ngay, 0) AS ngay_tam_giam,
    
    -- Giảm án: Tạm giữ (from base)
    COALESCE(b.tam_giu_nam, 0) AS nam_tam_giu,
    COALESCE(b.tam_giu_thang, 0) AS thang_tam_giu,
    COALESCE(b.tam_giu_ngay, 0) AS ngay_tam_giu,
    
    -- Giảm án: Ở trước (from base)
    COALESCE(b.o_truoc_nam, 0) AS nam_o_truoc,
    COALESCE(b.o_truoc_thang, 0) AS thang_o_truoc,
    COALESCE(b.o_truoc_ngay, 0) AS ngay_o_truoc,
    
    -- Giảm án: Từ GIAM_THOI_HANS
    COALESCE(g.tong_giam_nam, 0) AS tong_giam_nam,
    COALESCE(g.tong_giam_thang, 0) AS tong_giam_thang,
    COALESCE(g.tong_giam_ngay, 0) AS tong_giam_ngay,
    
    -- Tăng án: Trốn
    COALESCE(t.tong_ngay_tron, 0) AS tong_ngay_tron,
    COALESCE(t.so_lan_tron, 0) AS so_lan_tron,
    
    -- Tăng án: TĐC
    COALESCE(tdc.tong_ngay_tdc, 0) AS tong_ngay_tdc,
    COALESCE(tdc.so_lan_tdc, 0) AS so_lan_tdc,
    
    -- Tăng án: Hoãn
    COALESCE(h.tong_ngay_hoan, 0) AS tong_ngay_hoan,
    COALESCE(h.so_lan_hoan, 0) AS so_lan_hoan,
    
    -- Flags
    b.da_ra_trai,
    b.ngay_ra_trai
    
FROM {{ ref('int_pn_sentence_base') }} b
LEFT JOIN {{ ref('stg_giam_thoi_hans') }} g ON b.pham_nhan_id = g.pham_nhan_id
LEFT JOIN {{ ref('stg_tron_trais') }} t ON b.pham_nhan_id = t.pham_nhan_id
LEFT JOIN {{ ref('stg_tam_dinh_chis') }} tdc ON b.pham_nhan_id = tdc.pham_nhan_id
LEFT JOIN {{ ref('stg_hoan_thi_hanh_ans') }} h ON b.pham_nhan_id = h.pham_nhan_id

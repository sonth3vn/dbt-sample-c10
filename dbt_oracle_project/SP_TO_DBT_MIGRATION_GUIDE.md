# Chuyển Đổi Store Procedure Sang dbt - Bài Học & Phương Pháp

## Mở Đầu

Khi nhận được yêu cầu chuyển `SP_TINH_NGAY_HET_AN_GENERAL` (một stored procedure Oracle phức tạp) sang dbt, tôi nhận ra đây không đơn thuần là "dịch code" mà là bài toán **tái kiến trúc logic nghiệp vụ** sang một paradigm hoàn toàn khác.

---

## 1. Hiểu Bài Toán Cốt Lõi

### 1.1. Stored Procedure Là Gì?

Store procedure là **chương trình chạy trong database**, có thể:
- Nhận parameters
- Đọc/ghi dữ liệu
- Tính toán phức tạp với state (biến cục bộ)
- Trả về nhiều kết quả qua OUT parameters

### 1.2. dbt Model Là Gì?

dbt model là **SQL query được execute trong warehouse**, có đặc điểt:
- Không có state (stateless)
- Chỉ SELECT → tạo view hoặc table
- Không có input/output parameters theo nghĩa truyền thống
- Phụ thuộc vào các model khác qua `ref()`

### 1.3. Sự Khác Biệt Cốt Lõi

| STORED PROCEDURE | dbt MODEL |
|------------------|-----------|
| Có biến cục bộ | Chỉ có SQL |
| Xử lý tuần tự | Tính toán theo set-based |
| Có side effects | Declarative |
| Imperative | Pure SELECT |

---

## 2. Phân Tích Store Procedure

### 2.1. Đọc & Reverse Engineering

Bước đầu tiên là **hiểu SP làm gì**, không phải code của nó:

```sql
-- Lấy source code
SELECT LINE, TEXT 
FROM USER_SOURCE 
WHERE NAME = 'SP_TINH_NGAY_HET_AN_GENERAL' 
ORDER BY LINE;
```

### 2.2. Trích Xuất Business Logic

Qua đọc code, SP thực hiện các bước sau:

```
┌─────────────────────────────────────────────────────────────┐
│                    SP_TINH_NGAY_HET_AN_GENERAL               │
├─────────────────────────────────────────────────────────────┤
│  INPUT: PhamNhanID                                          │
│                                                             │
│  BƯỚC 1: Kiểm tra đã ra trại chưa?                        │
│           └─ Có → Lấy ngày ra, tính DA = ngày ra - bắt   │
│                                                             │
│  BƯỚC 2: Load dữ liệu từ PN_THI_HANH_AN                   │
│           - Ngày bắt                                        │
│           - Án phạt gốc (text)                              │
│           - Thời gian tạm giam/giữ/o_trước (text)           │
│                                                             │
│  BƯỚC 3: Load adjustments từ các bảng                     │
│           - GIAM_THOI_HANS (giảm án)                        │
│           - TRON_TRAIS (trốn)                              │
│           - TAM_DINH_CHIS (TĐC)                             │
│           - HOAN_THI_HANH_ANS (hoãn)                        │
│                                                             │
│  BƯỚC 4: Parse text → số                                   │
│           "7 năm" → 7 năm                                   │
│           "5 năm 2 tháng" → 5 năm, 2 tháng                 │
│                                                             │
│  BƯỚC 5: Tính ÁN_THỰC                                     │
│           ÁN_THỰC = ÁN_PHẠT - GIẢM_ÁN + TĂNG_ÁN           │
│                                                             │
│  BƯỚC 6: Tính DA (đã chấp hành)                          │
│           DA = SYSDATE - ngày_bắt - các khoảng không tính   │
│                                                             │
│  BƯỚC 7: Tính NGÀY_HẾT_HẠN                               │
│           NGÀY_HẾT_HẠN = ngày_bắt + ÁN_THỰC               │
│                                                             │
│  OUTPUT: ÁN_THỰC, DA, NGÀY_HẾT_HẠN, TRẠNG_THÁI           │
└─────────────────────────────────────────────────────────────┘
```

### 2.3. Xác Định Dependencies

```
PN_THI_HANH_AN ─────┬───► STG_PN_THI_HANH_AN
                    │
GIAM_THOI_HANS ─────┼───► STG_GIAM_THOI_HANS
                    │
TRON_TRAIS ─────────┼───► STG_TRON_TRAIS
                    │
TAM_DINH_CHIS ──────┼───► STG_TAM_DINH_CHIS
                    │
HOAN_THI_HANH_ANS ──┼───► STG_HOAN_THI_HANH_ANS
                    │
PN_KET_THUC_RA_TRAIS┴───► STG_PN_KET_THUC_RA_TRAIN
```

---

## 3. Phương Pháp Tiếp Cận

### 3.1. Nguyên Tắc "Transformation Pipeline"

Thay vì cố gắng viết một model lớn chứa tất cả logic, chia thành **layers**:

```
┌─────────────────────────────────────────────────────┐
│  STAGING LAYER (raw → parsed)                      │
│  ├── stg_pn_thi_hanh_an        (parse án phạt)     │
│  ├── stg_giam_thoi_hans         (parse giảm án)    │
│  ├── stg_tron_trais             (tổng ngày trốn)   │
│  ├── stg_tam_dinh_chis          (tổng ngày TĐC)    │
│  ├── stg_hoan_thi_hanh_ans      (tổng ngày hoãn)   │
│  └── stg_pn_ket_thuc_ra_train   (ngày ra trại)     │
├─────────────────────────────────────────────────────┤
│  INTERMEDIATE LAYER (join & aggregate)              │
│  ├── int_pn_sentence_base          (base info)      │
│  └── int_pn_sentence_adjustments  (all adjustments) │
├─────────────────────────────────────────────────────┤
│  MART LAYER (business metrics)                       │
│  └── fct_pn_sinh_con              (final result)    │
└─────────────────────────────────────────────────────┘
```

### 3.2. Lý Do Chia Layer

| Lý Do | Giải Thích |
|-------|------------|
| **Debug dễ** | Mỗi layer có thể inspect riêng |
| **Tái sử dụng** | Staging models có thể dùng cho báo cáo khác |
| **So sánh** | Dễ so sánh từng bước với SP gốc |
| **Maintainability** | Thay đổi một phần không ảnh hưởng toàn bộ |

---

## 4. Các Thách Thức & Giải Pháp

### 4.1. Thách Thức 1: Parse Text

**Vấn đề:** SP dùng function `FN_PARSE_THOI_GIAN_TEXT` để parse text như "7 năm 2 tháng 5 ngày".

**Giải pháp:** Tạo macro dbt gọi Oracle functions:

```sql
{% macro fn_parse_thoi_gian_text(text, unit) %}
CASE 
    WHEN {{ text }} IS NULL THEN 0
    WHEN REGEXP_INSTR(LOWER({{ text }}), '[0-9]+\s*(năm|nam)', 1, 1) = 0 THEN 0
    ELSE TO_NUMBER(NVL(REGEXP_SUBSTR(LOWER({{ text }}), '[0-9]+', 
        REGEXP_INSTR(LOWER({{ text }}), '[0-9]+\s*(năm|nam)', 1, 1)), '0'))
END
{% endmacro %}
```

**Bài học:** dbt không có built-in function → phải map sang Oracle functions.

### 4.2. Thách Thức 2: State vs Stateless

**Vấn đề:** SP tính DA bằng cách lấy SYSDATE trừ đi "các khoảng không tính" rồi so sánh với ngày bắt.

**Giải pháp:** dbt dùng `CURRENT_DATE` (tương đương SYSDATE):

```sql
CASE 
    WHEN da_ra_trai = 1 THEN TRUNC(CAST(ngay_ra_trai AS DATE)) - TRUNC(ngay_bat)
    ELSE TRUNC(CURRENT_DATE) - TRUNC(ngay_bat)
END AS tong_ngay_da_chap_hanh
```

### 4.3. Thách Thức 3: Kiểu Dữ Liệu Timestamp

**Vấn đề:** Một số cột là `TIMESTAMP(7)` không dùng được cho date arithmetic trực tiếp.

**Giải pháp:** Ép kiểu explicit:

```sql
FLOOR(CAST(NGAY_BAT_LAI AS DATE) - CAST(NGAY_TRON AS DATE))
```

### 4.4. Thách Thức 4: View Cần Schema Riêng

**Vấn đề:** Oracle không tự tạo schema mới như PostgreSQL.

**Giải pháp:** Dùng `alias` thay vì `schema` trong config:

```sql
{{ config(
    alias='STG_PN_THI_HANH_AN_DBT',  -- Chỉ đổi tên view
    materialized='view'
) }}
-- View sẽ nằm trong schema mặc định (QLPN) với tên mới
```

### 4.5. Thách Thức 5: Đặt Tên Trùng

**Vấn đề:** SP tạo view trùng tên với bảng gốc.

**Giải pháp:** Thêm suffix `_DBT` để phân biệt:

```
QLPN.STG_PN_THI_HANH_AN_DBT  (mới)
QLPN.PN_THI_HANH_AN          (gốc)
```

---

## 5. Quy Trình So Sánh Kết Quả

### 5.1. Phương Pháp

Để đảm bảo dbt model cho kết quả giống SP:

```sql
-- Test từng record
DECLARE 
    v_an_thuc_nam NUMBER;
    v_an_thuc_thang NUMBER;
    v_ngay_het_han DATE;
BEGIN
    SP_TINH_NGAY_HET_AN_GENERAL(
        p_PN_ID => 21880,
        p_AN_THUC_NAM => v_an_thuc_nam,
        p_AN_THUC_THANG => v_an_thuc_thang,
        p_NGAY_HET_HAN => v_ngay_het_han,
        ...
    );
    -- So sánh với
    SELECT AN_THUC_NAM, NGAY_HET_HAN 
    FROM QLPN.FCT_PN_SINH_CON_DBT
    WHERE PHAM_NHAN_ID = 21880;
END;
```

### 5.2. Kết Quả So Sánh

| ID | SP Result | dbt Result | Status |
|----|-----------|------------|--------|
| 21880 | AN=2 năm, HET=01-MAR-27 | AN=2, HET=01-MAR-27 | Khớp |
| 22009 | AN=7 năm + 367 ngày TĐC | AN=7 + 367 ngày | Khớp |
| 21865 | AN=2 năm 6 tháng | AN=2 năm 6 tháng | Khớp |

---

## 6. Mô Hình Tư Duy Tổng Quát

### 6.1. Decision Tree khi Chuyển SP → dbt

```
                    PHÂN TÍCH SP
                          │
                          ▼
              SP có INPUT parameters không?
            ┌─────────────┴─────────────┐
            CÓ                           KHÔNG
    (Cần parameter?)            (Chạy với fixed inputs?)
            │                           │
            ▼                           ▼
    Tạo source với              Có thể convert
    input mặc định              trực tiếp thành
                                  dbt model
            │
            ▼
    SP có STATE (biến cục bộ thay đổi)?
            ┌─────────────┴─────────────┐
            CÓ                           KHÔNG
    (Loop, IF thay                   (Chỉ tính toán
     đổi biến)                        đơn giản)
            │                           │
            ▼                           ▼
    KHÓ: Cần chia                 DỄ: Convert trực tiếp
    thành nhiều                    sang SQL tập hợp
    CTEs/WITH
```

### 6.2. Mapping Patterns

| SP Pattern | dbt Equivalent |
|------------|-----------------|
| `variable := value` | CTE alias: `value AS variable` |
| `SELECT INTO` | `SELECT ... INTO cte` |
| `FOR loop` | `GROUP BY` hoặc `JOIN` |
| `IF condition` | `CASE WHEN` |
| `Function call` | Macro hoặc subquery |
| `Temporary table` | CTE hoặc `{{ ref() }}` |

---

## 7. Cấu Trúc Project Đề Xuất

```
dbt_project/
├── dbt_project.yml          # Config chính
├── profiles.yml           # Database connection
├── packages.yml           # External packages
│
├── macros/
│   └── parse_utils.sql     # Macro cho parse functions
│
├── models/
│   ├── staging/
│   │   ├── stg_pn_thi_hanh_an.sql
│   │   ├── stg_giam_thoi_hans.sql
│   │   ├── stg_tron_trais.sql
│   │   ├── stg_tam_dinh_chis.sql
│   │   ├── stg_hoan_thi_hanh_ans.sql
│   │   └── stg_pn_ket_thuc_ra_train.sql
│   │
│   ├── intermediate/
│   │   ├── int_pn_sentence_base.sql
│   │   └── int_pn_sentence_adjustments.sql
│   │
│   └── marts/
│       └── fct_pn_sinh_con.sql
│
├── sources/
│   └── sources.yml          # Định nghĩa source tables
│
└── tests/
    └── unique_pn_id.sql     # Data tests
```

---

## 8. Checklist Chuyển Đổi

### Phase 1: Analysis
- [ ] Đọc và hiểu SP source code
- [ ] Trích xuất business logic
- [ ] Xác định input tables
- [ ] Xác định output fields
- [ ] Vẽ data flow diagram

### Phase 2: Design
- [ ] Thiết kế staging models
- [ ] Thiết kế intermediate models
- [ ] Thiết kế final mart model
- [ ] Xác định column aliases
- [ ] Đặt tên có suffix `_DBT`

### Phase 3: Implementation
- [ ] Tạo source definitions
- [ ] Viết staging models
- [ ] Viết intermediate models
- [ ] Viết final mart model
- [ ] Viết macros cho helper functions

### Phase 4: Testing
- [ ] Run `dbt compile`
- [ ] Run `dbt run`
- [ ] Inspect staging outputs
- [ ] So sánh với SP results
- [ ] Fix discrepancies

---

## 9. Kết Luận

Chuyển đổi SP sang dbt không phải là "copy-paste" mà là **tái diễn giải business logic** sang declarative SQL. Điều quan trọng:

1. **Hiểu business logic** trước khi code
2. **Chia nhỏ** thành các layer có ý nghĩa
3. **Test từng bước** để đảm bảo correctness
4. **Giữ nguyên tên** với suffix `_DBT` để tránh conflict
5. **So sánh kết quả** với SP gốc để validate

Kết quả là một dbt project có thể:
- Chạy bất kỳ lúc nào để refresh data
- Version control được
- Document được
- Test được
- Deploy dễ dàng qua CI/CD

---

## Phụ Lục: Kết Quả Thực Tế

### Views Đã Tạo

```
QLPN.STG_PN_THI_HANH_AN_DBT        -- Staging án phạt
QLPN.STG_GIAM_THOI_HANS_DBT        -- Staging giảm án
QLPN.STG_TRON_TRAIS_DBT            -- Staging trốn trại
QLPN.STG_TAM_DINH_CHIS_DBT         -- Staging TĐC
QLPN.STG_HOAN_THI_HANH_ANS_DBT     -- Staging hoãn
QLPN.STG_PN_KET_THUC_RA_TRAIN_DBT  -- Staging ra trại
QLPN.INT_PN_SENTENCE_BASE_DBT      -- Intermediate base
QLPN.INT_PN_SENTENCE_ADJUSTMENTS_DBT -- Intermediate adjustments
QLPN.FCT_PN_SINH_CON_DBT           -- Final fact table
```

### Các Table/View Source

| Table | Mục đích |
|-------|----------|
| PN_THI_HANH_AN | Thông tin thi hành án |
| GIAM_THOI_HANS | Bản ghi giảm án |
| TRON_TRAIS | Thông tin trốn trại |
| TAM_DINH_CHIS | Thông tin tạm đình chỉ |
| HOAN_THI_HANH_ANS | Thông tin hoãn thi hành |
| PN_KET_THUC_RA_TRAIS | Thông tin ra trại |

---

*Bài viết này được viết dựa trên quá trình thực tế chuyển đổi SP_TINH_NGAY_HET_AN_GENERAL sang dbt.*

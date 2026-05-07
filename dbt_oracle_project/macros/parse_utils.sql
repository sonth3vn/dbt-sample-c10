{# ============================================================
   MACRO: fn_parse_thoi_gian_text
   Purpose: Parse "X nam Y thang Z ngay" text into numeric value
   
   Logic matches the original Oracle function FN_PARSE_THOI_GIAN_TEXT:
   1. Convert to lowercase
   2. Find position of "[0-9]+ năm/nam/tháng/ngày"
   3. If found (pos > 0), extract number from that position
   4. Return 0 if not found or on error
   
   Example inputs:
   - "7 năm" -> returns 7 for NAM
   - "5 năm 2 tháng" -> returns 5 for NAM, 2 for THANG
   ============================================================ #}
{% macro fn_parse_thoi_gian_text(text, unit) %}

{%- set unit_lower = unit.lower() -%}

CASE 
    WHEN {{ text }} IS NULL THEN 0
{%- if unit_lower == 'nam' %}
    WHEN REGEXP_INSTR(LOWER({{ text }}), '[0-9]+\s*(năm|nam)', 1, 1) = 0 THEN 0
    ELSE TO_NUMBER(NVL(REGEXP_SUBSTR(LOWER({{ text }}), '[0-9]+', REGEXP_INSTR(LOWER({{ text }}), '[0-9]+\s*(năm|nam)', 1, 1)), '0'))
{%- elif unit_lower == 'thang' %}
    WHEN REGEXP_INSTR(LOWER({{ text }}), '[0-9]+\s*(tháng|thang)', 1, 1) = 0 THEN 0
    ELSE TO_NUMBER(NVL(REGEXP_SUBSTR(LOWER({{ text }}), '[0-9]+', REGEXP_INSTR(LOWER({{ text }}), '[0-9]+\s*(tháng|thang)', 1, 1)), '0'))
{%- elif unit_lower == 'ngay' %}
    WHEN REGEXP_INSTR(LOWER({{ text }}), '[0-9]+\s*(ngày|ngay)', 1, 1) = 0 THEN 0
    ELSE TO_NUMBER(NVL(REGEXP_SUBSTR(LOWER({{ text }}), '[0-9]+', REGEXP_INSTR(LOWER({{ text }}), '[0-9]+\s*(ngày|ngay)', 1, 1)), '0'))
{%- else %}
    ELSE 0
{%- endif %}
END

{% endmacro %}

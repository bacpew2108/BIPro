# Specification Quality Checklist: Hoàn thiện Phase P — custom visual, dự án .pbip, mẫu .pbit

**Purpose**: Validate specification completeness and quality before proceeding to planning
**Created**: 2026-12-07
**Feature**: [spec.md](../spec.md)

## Content Quality

- [x] No implementation details (languages, frameworks, APIs)
- [x] Focused on user value and business needs
- [x] Written for non-technical stakeholders
- [x] All mandatory sections completed

## Requirement Completeness

- [x] No [NEEDS CLARIFICATION] markers remain
- [x] Requirements are testable and unambiguous
- [x] Success criteria are measurable
- [x] Success criteria are technology-agnostic (no implementation details)
- [x] All acceptance scenarios are defined
- [x] Edge cases are identified
- [x] Scope is clearly bounded
- [x] Dependencies and assumptions identified

## Feature Readiness

- [x] All functional requirements have clear acceptance criteria
- [x] User scenarios cover primary flows
- [x] Feature meets measurable outcomes defined in Success Criteria
- [x] No implementation details leak into specification

## Notes

- Đường dẫn và tên mục trong tệp (`Report/CustomVisuals/<guid>/`, `CustomVisualMetadata`, `definition.pbism` 4.2…) là hợp đồng định dạng với Power BI Desktop quan sát được, không phải chi tiết cài đặt; giữ trong spec vì tiêu chí golden cần chúng (như các spec `013`–`021`).
- Ba điểm `[SUY ĐOÁN]` (Apply external changes, nhập lại cùng `guid`, nút phụ của Load) để kiểm ở cổng thử, không chặn plan.
- Lệch nguyên tắc IV trong buổi quan sát (npm trong scratchpad) đã ghi ở `docs/phase-p-evidence/QUAN-SAT.md` §4.

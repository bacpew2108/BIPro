#!/bin/zsh
# ui-coverage.sh — kiểm sổ phủ UI test (docs/ui-test/COVERAGE.tsv) so với mã nguồn.
# Hợp đồng: specs/017-i-ui-test-xcode/contracts/coverage-ledger.md
#
#   zsh scripts/ui-coverage.sh check [--final]   kiểm sổ (--final cấm `pending`)
#   zsh scripts/ui-coverage.sh report            tóm tắt theo kind × status
#   zsh scripts/ui-coverage.sh skeleton          thêm dòng `pending` cho mục còn thiếu
#   zsh scripts/ui-coverage.sh selftest          tự kiểm công cụ bằng dữ liệu giả
exec python3 "${0:A:h}/ui_coverage.py" "$@"

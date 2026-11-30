import PBIXKit
import SwiftUI

/// Ngăn `Đồng bộ slicer` (View ▸ Sync slicers — Phase L Đợt 3, L3-04).
/// Hiển thị ma trận các trang với 2 cột Đồng bộ (Sync) và Hiển thị (Visible) cùng tên nhóm `visual.syncGroup`.
struct SyncSlicersPane: View {
    @Bindable var state: DocumentState
    let onClose: () -> Void

    @State private var groupNameDraft = ""

    private static let slicerTypes: Set<String> = ["slicer", "advancedSlicerVisual", "listSlicer", "textSlicer"]

    private var selectedSlicer: ReportVisual? {
        guard let v = state.visual, Self.slicerTypes.contains(v.type) else { return nil }
        return v
    }

    var body: some View {
        VStack(spacing: 0) {
            PaneHeader(title: bi("Đồng bộ slicer", "Sync slicers"), symbol: "arrow.triangle.2.circlepath", collapse: onClose)
            if let slicer = selectedSlicer, let currentPageID = state.pageID {
                let currentGroup = slicer.syncGroup
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(bi("Slicer đang chọn", "Selected slicer"))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(DS.Palette.secondaryLabel)
                            Text(slicerDisplayTitle(slicer))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(DS.Palette.label)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(bi("Tên nhóm đồng bộ (syncGroup)", "Sync group name"))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(DS.Palette.secondaryLabel)
                            HStack(spacing: 6) {
                                TextField(defaultGroupName(for: slicer), text: $groupNameDraft)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 11.5))
                                    .disabled(!state.editMode || !state.canEditLayout)
                                Button(bi("Đặt", "Set")) {
                                    let trimmed = groupNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                                    let group = trimmed.isEmpty ? nil : VisualSyncGroup(groupName: trimmed, fieldChanges: false, filterChanges: true)
                                    state.layout.setVisualSyncGroup(group, visualID: slicer.id, on: currentPageID)
                                }
                                .controlSize(.small)
                                .disabled(!state.editMode || !state.canEditLayout)
                            }
                        }

                        Divider()

                        // Page matrix header
                        HStack(spacing: 6) {
                            Text(bi("Trang", "Page"))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(DS.Palette.secondaryLabel)
                            Spacer()
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 11))
                                .foregroundStyle(DS.Palette.secondaryLabel)
                                .frame(width: 28)
                                .help(bi("Đồng bộ bộ lọc", "Sync filters"))
                            Image(systemName: "eye")
                                .font(.system(size: 11))
                                .foregroundStyle(DS.Palette.secondaryLabel)
                                .frame(width: 28)
                                .help(bi("Hiển thị trên trang", "Visible on page"))
                        }

                        let activeGroupName = currentGroup?.groupName ?? defaultGroupName(for: slicer)
                        ForEach(state.pages) { page in
                            let match = matchingSlicer(on: page, reference: slicer, groupName: currentGroup?.groupName)
                            let isSynced = match?.syncGroup?.filterChanges == true && match?.syncGroup?.groupName == activeGroupName
                            let isVisible = match.map { !state.interaction.isHidden($0) } ?? false
                            HStack(spacing: 6) {
                                Text(page.displayName)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(DS.Palette.label)
                                    .lineLimit(1)
                                Spacer()
                                Button {
                                    toggleSync(on: page, match: match, reference: slicer, groupName: activeGroupName, currentlySynced: isSynced)
                                } label: {
                                    Image(systemName: isSynced ? "checkmark.square.fill" : "square")
                                        .font(.system(size: 13))
                                        .foregroundStyle(isSynced ? DS.Palette.accentBrand : DS.Palette.secondaryLabel)
                                        .frame(width: 28, height: 22)
                                }
                                .buttonStyle(.plain).biHover()
                                .disabled(!state.editMode || !state.canEditLayout || match == nil)
                                .help(match == nil
                                      ? bi("Trang này chưa có slicer cùng trường", "This page has no slicer for the same field")
                                      : bi("Bật/tắt đồng bộ slicer trên trang \(page.displayName)", "Toggle slicer sync on \(page.displayName)"))

                                Button {
                                    if let match {
                                        state.interaction.toggleHidden(match)
                                    }
                                } label: {
                                    Image(systemName: isVisible ? "eye.fill" : "eye.slash")
                                        .font(.system(size: 12))
                                        .foregroundStyle(isVisible ? DS.Palette.accentBrand : DS.Palette.tertiaryLabel)
                                        .frame(width: 28, height: 22)
                                }
                                .buttonStyle(.plain).biHover()
                                .disabled(match == nil)
                                .help(bi("Ẩn/hiện slicer trên trang \(page.displayName)", "Toggle slicer visibility on \(page.displayName)"))
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    .padding(12)
                }
                .onAppear {
                    groupNameDraft = currentGroup?.groupName ?? defaultGroupName(for: slicer)
                }
                .onChange(of: state.visualID) { _, _ in
                    groupNameDraft = selectedSlicer?.syncGroup?.groupName ?? selectedSlicer.map(defaultGroupName(for:)) ?? ""
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 24))
                        .foregroundStyle(DS.Palette.tertiaryLabel)
                    Text(bi("Chọn một slicer trên trang để đồng bộ giữa các trang.", "Select a slicer on the canvas to sync it across pages."))
                        .font(DS.Typeface.bodySmall)
                        .foregroundStyle(DS.Palette.secondaryLabel)
                        .multilineTextAlignment(.center)
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(DS.Palette.canvas)
    }

    private func slicerDisplayTitle(_ slicer: ReportVisual) -> String {
        if let f = slicer.fields.first {
            return "\(f.entity)[\(f.property)]"
        }
        return bi("Slicer (\(slicer.id.prefix(6)))", "Slicer (\(slicer.id.prefix(6)))")
    }

    private func defaultGroupName(for slicer: ReportVisual) -> String {
        if let f = slicer.fields.first {
            return "\(f.entity).\(f.property)"
        }
        return "SyncGroup_\(slicer.id.prefix(6))"
    }

    private func matchingSlicer(on page: ReportPage, reference: ReportVisual, groupName: String?) -> ReportVisual? {
        if let exact = page.visuals.first(where: { $0.id == reference.id }) { return exact }
        if let g = groupName, let byGroup = page.visuals.first(where: { Self.slicerTypes.contains($0.type) && $0.syncGroup?.groupName == g }) {
            return byGroup
        }
        if let refField = reference.fields.first {
            return page.visuals.first { v in
                Self.slicerTypes.contains(v.type) && v.fields.contains { $0.entity == refField.entity && $0.property == refField.property }
            }
        }
        return nil
    }

    private func toggleSync(on page: ReportPage, match: ReportVisual?, reference: ReportVisual, groupName: String, currentlySynced: Bool) {
        guard let match else { return }
        if currentlySynced {
            state.layout.setVisualSyncGroup(nil, visualID: match.id, on: page.id)
        } else {
            let group = VisualSyncGroup(groupName: groupName, fieldChanges: false, filterChanges: true)
            if let currentPageID = state.pageID, reference.syncGroup == nil {
                state.layout.setVisualSyncGroup(group, visualID: reference.id, on: currentPageID)
            }
            state.layout.setVisualSyncGroup(group, visualID: match.id, on: page.id)
        }
    }
}

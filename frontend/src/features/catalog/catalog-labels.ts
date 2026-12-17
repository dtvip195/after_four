const lifecycleActionLabels: Readonly<Record<string, string>> = {
  activate: "Kích hoạt",
  archive: "Lưu trữ",
  deactivate: "Ngừng hoạt động",
  restore: "Khôi phục",
}

function catalogLifecycleActionLabel(action: string) {
  return lifecycleActionLabels[action] ?? "Chuyển trạng thái"
}

export { catalogLifecycleActionLabel }

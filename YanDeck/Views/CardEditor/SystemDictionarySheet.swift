import SwiftUI
import UIKit

struct SystemDictionarySheet: View {
    @Environment(\.dismiss) private var dismiss
    let term: String

    private var cleanTerm: String {
        term.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        Group {
            if !cleanTerm.isEmpty && UIReferenceLibraryViewController.dictionaryHasDefinition(forTerm: cleanTerm) {
                DictionaryViewControllerWrapper(term: cleanTerm)
                    .ignoresSafeArea()
            } else {
                NavigationStack {
                    VStack(spacing: 16) {
                        ContentUnavailableView(
                            "系統字典尚無「\(cleanTerm)」的定義",
                            systemImage: "character.book.closed",
                            description: Text("iOS 內建字典需先在「設定 → 一般 → 辭典」勾選英漢或牛津英語辭典即可免費離線查詢。")
                        )
                        Button("關閉") { dismiss() }
                            .buttonStyle(YanPrimaryButtonStyle())
                            .padding(.horizontal)
                    }
                    .yanPageBackground()
                    .navigationTitle("內建字典")
                    .navigationBarTitleDisplayMode(.inline)
                }
            }
        }
    }
}

private struct DictionaryViewControllerWrapper: UIViewControllerRepresentable {
    let term: String

    func makeUIViewController(context: Context) -> UIReferenceLibraryViewController {
        UIReferenceLibraryViewController(term: term)
    }

    func updateUIViewController(_ uiViewController: UIReferenceLibraryViewController, context: Context) {}
}

import SwiftUI

struct PetSourcePicker: View {
    let sources: [PetSource]
    @Binding var selection: String

    var body: some View {
        let all = BuddyChoiceMenu.Choice(id: "", title: L("全部来源", "All sources"))
        let available = sources.filter(\.enabled).map { BuddyChoiceMenu.Choice(id: $0.id, title: $0.name) }
        BuddyChoiceMenu(choices: [all] + available, selectedID: selection,
                        label: L("来源筛选", "Filter by source"), identifier: "pet-source-filter") {
            selection = $0
        }
    }
}

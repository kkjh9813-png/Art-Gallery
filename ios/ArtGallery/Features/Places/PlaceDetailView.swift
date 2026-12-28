// 미술관 한 곳과 전시회 하나의 화면
import GalleryCore
import MapKit
import SwiftData
import SwiftUI

private func byDate(_ artworks: [Artwork]?) -> [Artwork] { (artworks ?? []).sorted { ($0.takenAt ?? .distantPast) > ($1.takenAt ?? .distantPast) } }

struct PlaceDetailView: View {
    @Bindable var place: Place
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var isEditing = false
    @State private var isDeleting = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if !place.cityLine.isEmpty { Text(place.cityLine).foregroundStyle(.secondary) }
                if let point = place.coordinate {
                    let center = CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude)
                    Map(initialPosition: .region(MKCoordinateRegion(center: center, latitudinalMeters: 800, longitudinalMeters: 800)), interactionModes: []) { Marker(place.name, coordinate: center) }
                        .frame(height: 160).clipShape(.rect(cornerRadius: 6))
                }
                // 전시회별로 나눠서 보여 줍니다.
                ForEach((place.exhibitions ?? []).sorted { ($0.startDate ?? .distantPast) > ($1.startDate ?? .distantPast) }) { show in
                    group(show.title, show.period, byDate(show.artworks), link: show)
                }
                let rest = byDate(place.artworks).filter { $0.exhibition == nil }
                if !rest.isEmpty { group("상설·그 밖의 작품", "", rest, link: nil) }
            }
            .padding()
        }
        .navigationTitle(place.name)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                FavoriteButton(isOn: $place.isFavorite)
                Menu {
                    Button("수정", systemImage: "pencil") { isEditing = true }
                    Button("삭제", systemImage: "trash", role: .destructive) { isDeleting = true }
                } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel("더 보기")
            }
        }
        .sheet(isPresented: $isEditing) { PlaceEditView(place: place) }
        .confirmationDialog("‘\(place.name)’을(를) 지울까요?", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("삭제", role: .destructive) { context.delete(place); try? context.save(); dismiss() }
        } message: { Text("이곳의 전시회 정보도 지워집니다. 작품과 사진은 남습니다.") }
    }

    private func group(_ title: String, _ note: String, _ artworks: [Artwork], link: Exhibition?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let link { NavigationLink(value: Route.exhibition(link)) { Label(title, systemImage: "chevron.right").labelStyle(TrailingIcon()).font(.headline) } } else { Text(title).font(.headline) }
            if !note.isEmpty { Text(note).font(.caption).foregroundStyle(.secondary) }
            if artworks.isEmpty { Text("아직 작품이 없어요.").foregroundStyle(.secondary) } else { ArtworkGrid(artworks: artworks) }
        }
    }
}

private struct TrailingIcon: LabelStyle {
    func makeBody(configuration: Configuration) -> some View { HStack(spacing: 4) { configuration.title; configuration.icon.font(.caption) } }
}

struct ExhibitionDetailView: View {
    @Bindable var exhibition: Exhibition
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var isEditing = false
    @State private var isDeleting = false
    @State private var isSplitting = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    if let place = exhibition.place { NavigationLink([place.name, place.cityLine].filter { !$0.isEmpty }.joined(separator: ", "), value: Route.place(place)) }
                    if !exhibition.period.isEmpty { Text(exhibition.period).foregroundStyle(.secondary) }
                }
                Button("상설 작품이 섞였나요? 나누기", systemImage: "rectangle.split.2x1") { isSplitting = true }.font(.subheadline)
                ArtworkGrid(artworks: byDate(exhibition.artworks))
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding()
        }
        .navigationTitle(exhibition.title)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                FavoriteButton(isOn: $exhibition.isFavorite)
                Menu {
                    Button("상설·특별전 나누기", systemImage: "rectangle.split.2x1") { isSplitting = true }
                    Button("수정", systemImage: "pencil") { isEditing = true }
                    Button("삭제", systemImage: "trash", role: .destructive) { isDeleting = true }
                } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel("더 보기")
            }
        }
        .sheet(isPresented: $isSplitting) { VisitSplitView(show: exhibition) }
        .sheet(isPresented: $isEditing) { ExhibitionEditView(exhibition: exhibition) }
        .confirmationDialog("이 전시회 정보를 지울까요?", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("삭제", role: .destructive) { context.delete(exhibition); try? context.save(); dismiss() }
        } message: { Text("작품과 사진은 남습니다.") }
    }
}

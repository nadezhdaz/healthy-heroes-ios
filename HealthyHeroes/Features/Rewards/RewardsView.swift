import SwiftUI

struct RewardsView: View {
    @State private var rewardCatalog: [Reward] = []
    @State private var profile: ChildProfile?
    @State private var entries: [FoodLogEntry] = []
    @State private var errorMessage: String?
    @State private var isLoading = true
    @State private var hasLoaded = false

    let profileRepository: any ProfileRepository
    let rewardCatalogRepository: any RewardCatalogRepository
    let eventBus: AppEventBus
    let router: AppRouter
    let foodLogRepository: any FoodLogRepository

    private var rewards: [Reward] {
        let unlocked = Set(profile?.unlockedRewardIDs ?? [])
        return rewardCatalog.filter { unlocked.contains($0.id) }
    }

    private var milestoneQuests: [Quest] {
        profile?.quests.filter { $0.type == .milestone } ?? []
    }

    var body: some View {
        LandscapeGameScreen(title: "REWARDS", backgroundAssetID: "rewards_background", titleColor: GameDesign.purple) { _ in
            if !hasLoaded {
                if isLoading {
                    GameLoadingView()
                } else if let errorMessage {
                    GameLoadErrorView(message: errorMessage) { Task { await load() } }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack {
                            Button("Wardrobe") { router.show(.wardrobe) }
                            Button("Sticker Album") { router.show(.stickerAlbum) }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(GameDesign.green)
                        .frame(minHeight: 44)

                        Text("\(profile?.progress.totalXP ?? 0) XP earned")
                            .font(GameDesign.font(24, weight: .bold))
                        if let errorMessage {
                            Text(errorMessage)
                            Button("Retry") { Task { await load() } }
                        }
                        if rewards.isEmpty {
                            Text("Complete a quest to discover your first reward.")
                        }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 12)], spacing: 12) {
                            ForEach(rewards) { reward in
                                Button { router.present(.mysteryPack([reward.id])) } label: {
                                    VStack(spacing: 10) {
                                        DesignImageView(assetID: reward.assetID, contentMode: .fit) {
                                            Image(systemName: "gift.fill").resizable().scaledToFit()
                                        }
                                        .frame(height: 76)
                                        Text(reward.title).font(.headline)
                                        Text(profile?.openedRewardIDs?.contains(reward.id) == true ? "View reward" : "Open gift").font(.caption)
                                    }
                                    .foregroundStyle(GameDesign.purple)
                                    .padding(14)
                                    .frame(maxWidth: .infinity, minHeight: 160)
                                    .background(GameDesign.cream, in: RoundedRectangle(cornerRadius: 18))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        if !milestoneQuests.isEmpty {
                            Text("Milestone rewards").font(.title2.bold())
                            ForEach(milestoneQuests) { quest in
                                let reward = rewardCatalog.first { $0.id == quest.rewardID }
                                let unlocked = quest.rewardID == nil ? quest.status != .active : profile?.unlockedRewardIDs.contains(quest.rewardID ?? "") == true
                                HStack(spacing: 12) {
                                    if let assetID = quest.assetID {
                                        DesignImageView(assetID: assetID, contentMode: .fit) {
                                            Image(systemName: "seal.fill")
                                        }
                                        .frame(width: 44, height: 44)
                                        .opacity(unlocked ? 1 : 0.4)
                                    }
                                    Image(systemName: unlocked ? "checkmark.seal.fill" : "lock.fill")
                                        .foregroundStyle(unlocked ? GameDesign.green : GameDesign.purple)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(quest.title).font(.headline)
                                        Text(quest.rewardID == nil ? "\(quest.currentProgress)/\(quest.target) healthy choices" : reward?.title ?? "Reward unavailable").font(.subheadline)
                                    }
                                    Spacer()
                                    Text(unlocked ? "Unlocked" : "Locked").font(.caption.bold())
                                }
                                .padding(12)
                                .background(GameDesign.cream, in: RoundedRectangle(cornerRadius: 12))
                                .accessibilityElement(children: .combine)
                            }
                        }
                        Text("Achievements").font(.title2.bold())
                        ForEach(profile?.quests.filter { $0.status != .active } ?? []) { quest in
                            Label(quest.title, systemImage: "checkmark.seal.fill")
                                .foregroundStyle(GameDesign.green)
                        }
                        Text("Your healthy choices").font(.title2.bold())
                        if entries.isEmpty { Text("Your progress story starts with your first healthy choice.") }
                        ForEach(entries.reversed()) { entry in
                            HStack {
                                Text(entry.customTitle ?? entry.category.title)
                                Spacer()
                                Text(entry.createdAt, format: .dateTime.month().day().hour().minute())
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(12)
                            .background(GameDesign.cream, in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                    .padding(4)
                }
            }
        }
        .task { await load() }
        .onReceive(eventBus.events) { event in
            if case .profileUpdated = event { Task { await load() } }
        }
    }

    @MainActor
    private func load() async {
        isLoading = !hasLoaded
        errorMessage = nil
        defer { isLoading = false }
        do {
            let loadedProfile = try await profileRepository.loadProfile()
            let loadedCatalog = try rewardCatalogRepository.allRewards()
            let loadedEntries = try await foodLogRepository.fetchEntries()
            try Task.checkCancellation()
            profile = loadedProfile
            rewardCatalog = loadedCatalog
            entries = loadedEntries
            hasLoaded = true
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = "Could not load your rewards. Please try again."
        }
    }
}

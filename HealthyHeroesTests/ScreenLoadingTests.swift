import SwiftUI
import UIKit
import XCTest
@testable import HealthyHeroes

@MainActor
final class ScreenLoadingTests: XCTestCase {
    func testReturningThroughNavigationDoesNotLeaveMainCoveredByLoader() async throws {
        let router = AppRouter()
        let repository = InMemoryProfileRepository(profile: makeProfile(selectedClass: .knight))
        let container = AppDependencyContainer(router: router, eventBus: AppEventBus(), assetResolver: AssetResolver(),
                                               gameStateRepository: repository,
                                               rewardCatalogRepository: StaticRewardCatalogRepository(rewards: []),
                                               gameConfigRepository: StaticGameConfigRepository(quests: []))
        let ready = expectation(description: "Main artwork ready")
        var completed = false
        let size = CGSize(width: 393, height: 852)
        let view = LoadingNavigationHost(container: container, router: router)
            .onPreferenceChange(DesignImageReadinessKey.self) { readiness in
                if !completed, !readiness.isEmpty, readiness.values.allSatisfy({ $0 }) {
                    completed = true
                    ready.fulfill()
                }
            }
            .frame(width: size.width, height: size.height)
            .ignoresSafeArea()
        let controller = UIHostingController(rootView: view)
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        await fulfillment(of: [ready], timeout: 5)
        try await Task.sleep(for: .milliseconds(200))
        func heroPixels() throws -> Data {
            controller.view.layoutIfNeeded()
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                controller.view.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: true)
            }
            let source = try XCTUnwrap(image.cgImage)
            // Below the loader, the forest or pants must be visible instead of the cream loading screen.
            let scene = try rgbaPixel(in: source, x: 180, y: 600)
            XCTAssertLessThan(scene[0], 230)
            XCTAssertGreaterThan(scene[1], scene[0])
            let crop = try XCTUnwrap(source.cropping(to: CGRect(x: 150, y: 350, width: 90, height: 160)))
            return try XCTUnwrap(UIImage(cgImage: crop).pngData())
        }
        let initialHero = try heroPixels()
        capture(controller, size: size, name: "navigation-main-initial")
        for route in [AppRoute.map, .wardrobe, .quests] {
            router.show(route)
            try await Task.sleep(for: .milliseconds(300))
            let requestsBeforeReturning = repository.loadCount
            router.pop()
            try await Task.sleep(for: .milliseconds(400))
            capture(controller, size: size, name: "navigation-main-return-\(route)")
            XCTAssertEqual(try heroPixels(), initialHero, "Main remains covered after returning from \(route)")
            XCTAssertLessThanOrEqual(repository.loadCount, requestsBeforeReturning + 1,
                                     "Returning must not rerun the root bootstrap as well as refresh Main")
        }
    }

    func testKnightBodyDoesNotProtrudeAboveSleevesOrBoots() async throws {
        let ready = expectation(description: "Knight artwork loaded")
        var completed = false
        let size = CGSize(width: 500, height: 500 * HeroArtwork.canvasAspectHeight)
        let view = HeroArtwork(appearance: CharacterAppearance(), equippedItemIDs: [], selectedClass: .knight)
            .onPreferenceChange(DesignImageReadinessKey.self) { readiness in
                if !completed, !readiness.isEmpty, readiness.values.allSatisfy({ $0 }) {
                    completed = true
                    ready.fulfill()
                }
            }
            .frame(width: size.width, height: size.height)
            .background(Color.cyan)
            .ignoresSafeArea()
        let controller = UIHostingController(rootView: view)
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        await fulfillment(of: [ready], timeout: 5)
        try await Task.sleep(for: .milliseconds(100))
        controller.view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            controller.view.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: true)
        }
        let source = try XCTUnwrap(rendered.cgImage)
        func pixel(_ x: Int, _ y: Int) throws -> [UInt8] { try rgbaPixel(in: source, x: x, y: y) }
        // These points used to contain exposed skin outside the sleeve/boot silhouettes.
        for (x, y) in [(175, 234), (319, 227), (168, 474), (330, 474)] {
            XCTAssertEqual(try pixel(x, y), try pixel(0, 0), "Skin protrudes at \(x),\(y)")
        }
        // Allow the antialiased shoulder edge, but reject a full strip of exposed skin.
        XCTAssertLessThan(try pixel(304, 220)[0], 80)
        XCTAssertNotEqual(try pixel(250, 270), try pixel(0, 0), "The clothed hero must be visible")
        let attachment = XCTAttachment(image: rendered)
        attachment.name = "knight-costume-alignment"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testArtworkReadinessWaitsForEveryInstanceOfEveryLayer() {
        var readiness = DesignImageReadinessKey.defaultValue
        DesignImageReadinessKey.reduce(value: &readiness) { ["background": true, "shirt": false] }
        DesignImageReadinessKey.reduce(value: &readiness) { ["background": false, "face": true] }
        XCTAssertEqual(readiness, ["background": false, "shirt": false, "face": true])
    }

    func testMainArtworkFinishesLoadingInPhoneAndTabletLayouts() async throws {
        for size in [CGSize(width: 320, height: 568), CGSize(width: 1194, height: 834)] {
            let repository = SuspendedProfileRepository()
            let started = expectation(description: "Profile loading")
            let artworkReady = expectation(description: "All scene images ready")
            repository.onLoad = { started.fulfill() }
            var finalReadiness: [String: Bool] = [:]
            var completed = false
            let view = MainView(viewModel: makeModel(repository))
                .onPreferenceChange(DesignImageReadinessKey.self) { readiness in
                    guard !completed, !readiness.isEmpty, readiness.values.allSatisfy({ $0 }) else { return }
                    completed = true
                    finalReadiness = readiness
                    artworkReady.fulfill()
                }
                .frame(width: size.width, height: size.height)
                .ignoresSafeArea()
            let controller = UIHostingController(rootView: view)
            let window = UIWindow(frame: CGRect(origin: .zero, size: size))
            window.rootViewController = controller
            window.makeKeyAndVisible()
            defer { window.isHidden = true }
            await fulfillment(of: [started], timeout: 3)
            capture(controller, size: size, name: "main-before-profile")
            var profile = makeProfile(selectedClass: .princess)
            profile.character.equippedItemIDs = ["wardrobe_leaf_cape"]
            repository.finish(.success(profile))
            await fulfillment(of: [artworkReady], timeout: 10)
            for assetID in ["hero_body_nude_no_head", profile.character.appearance.faceStyle,
                            profile.character.appearance.hairStyle, "wardrobe_leaf_cape"]
                + CharacterClass.princess.starterClothingAssetIDs
                + CharacterClass.princess.starterAccessoryAssetIDs {
                XCTAssertEqual(finalReadiness[assetID], true, assetID)
            }
            let background = size.width < size.height ? "Phone_Forest-background" : "main_forest_background"
            XCTAssertEqual(finalReadiness[background], true)
            try await Task.sleep(for: .milliseconds(100))
            capture(controller, size: size, name: "main-artwork-ready")
        }
    }

    func testMissingArtworkSettlesOnPlaceholder() async {
        let settled = expectation(description: "Missing image settled")
        var completed = false
        let controller = UIHostingController(rootView:
            DesignImageView(assetID: "missing-test-artwork", contentMode: .fit) { Color.clear }
                .onPreferenceChange(DesignImageReadinessKey.self) { readiness in
                    if !completed, readiness["missing-test-artwork"] == true {
                        completed = true
                        settled.fulfill()
                    }
                }
        )
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        await fulfillment(of: [settled], timeout: 3)
    }

    func testMainWaitsForInitialDataAndKeepsItDuringRefresh() async {
        let repository = SuspendedProfileRepository()
        let model = makeModel(repository)
        XCTAssertTrue(model.isLoading)
        XCTAssertFalse(model.hasLoaded)

        var started = expectation(description: "Initial request")
        repository.onLoad = { started.fulfill() }
        var task = Task { await model.load() }
        await fulfillment(of: [started], timeout: 2)
        XCTAssertTrue(model.isLoading)
        XCTAssertNil(model.profile)
        let profile = makeProfile(selectedClass: .princess)
        repository.finish(.success(profile))
        await task.value
        XCTAssertFalse(model.isLoading)
        XCTAssertTrue(model.hasLoaded)
        XCTAssertEqual(model.selectedClass, .princess)

        started = expectation(description: "Refresh request")
        repository.onLoad = { started.fulfill() }
        task = Task { await model.load() }
        await fulfillment(of: [started], timeout: 2)
        XCTAssertFalse(model.isLoading)
        XCTAssertTrue(model.hasLoaded)
        XCTAssertEqual(model.selectedClass, .princess)
        repository.finish(.failure(LoadingTestError.offline))
        await task.value
        XCTAssertNotNil(model.errorMessage)
        XCTAssertTrue(model.hasLoaded)
        XCTAssertEqual(model.selectedClass, .princess)
    }

    func testInitialErrorCanBeRetriedAndCancellationDoesNotCreateProfile() async {
        let repository = SuspendedProfileRepository()
        let model = makeModel(repository)
        var started = expectation(description: "Failing request")
        repository.onLoad = { started.fulfill() }
        var task = Task { await model.load() }
        await fulfillment(of: [started], timeout: 2)
        repository.finish(.failure(LoadingTestError.offline))
        await task.value
        XCTAssertFalse(model.isLoading)
        XCTAssertFalse(model.hasLoaded)
        XCTAssertNotNil(model.errorMessage)

        started = expectation(description: "Cancelled retry")
        repository.onLoad = { started.fulfill() }
        task = Task { await model.load() }
        await fulfillment(of: [started], timeout: 2)
        XCTAssertTrue(model.isLoading)
        XCTAssertNil(model.errorMessage)
        task.cancel()
        repository.finish(.success(nil))
        await task.value
        XCTAssertFalse(model.isLoading)
        XCTAssertFalse(model.hasLoaded)
        XCTAssertNil(model.errorMessage)
        XCTAssertTrue(repository.savedProfiles.isEmpty)

        started = expectation(description: "Successful retry")
        repository.onLoad = { started.fulfill() }
        task = Task { await model.load() }
        await fulfillment(of: [started], timeout: 2)
        repository.finish(.success(nil))
        await task.value
        XCTAssertTrue(model.hasLoaded)
        XCTAssertFalse(model.isLoading)
        XCTAssertNil(model.errorMessage)
        XCTAssertEqual(repository.savedProfiles.count, 1)
    }

    func testLoadingAccessibilityTranslationsAndArtworkAreBundled() throws {
        for (language, expected) in [("en", "Loading"), ("ru", "Загрузка")] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try XCTUnwrap(Bundle(path: path))
            XCTAssertEqual(bundle.localizedString(forKey: "loading.accessibility", value: nil, table: nil), expected)
        }
        XCTAssertNotNil(UIImage(named: "DumplingLoaderPot"))
        XCTAssertNotNil(UIImage(named: "DumplingLoaderDumpling"))
    }

    func testCancelledRequestIgnoresLateRepositoryFailure() async {
        let repository = SuspendedProfileRepository()
        let model = makeModel(repository)
        let started = expectation(description: "Request before cancellation")
        repository.onLoad = { started.fulfill() }
        let task = Task { await model.load() }
        await fulfillment(of: [started], timeout: 2)
        task.cancel()
        repository.finish(.failure(LoadingTestError.offline))
        await task.value
        XCTAssertFalse(model.isLoading)
        XCTAssertFalse(model.hasLoaded)
        XCTAssertNil(model.errorMessage)
    }

    func testAnimationRespectsSystemMotionSetting() async throws {
        let view = GameLoadingView()
            .environment(\.scenePhase, .active)
            .frame(width: 260, height: 260)
            .background(GameDesign.cream)
        let controller = UIHostingController(rootView: view)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 260, height: 260))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(150))
        func pixels() -> Data? {
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: 260, height: 260))
            return renderer.image { _ in
                controller.view.drawHierarchy(in: controller.view.bounds, afterScreenUpdates: true)
            }.pngData()
        }
        let first = try XCTUnwrap(pixels())
        try await Task.sleep(for: .milliseconds(300))
        let second = try XCTUnwrap(pixels())
        print("LOADER Reduce Motion enabled: \(UIAccessibility.isReduceMotionEnabled)")
        if UIAccessibility.isReduceMotionEnabled {
            XCTAssertEqual(first, second, "Reduce Motion must keep the whole composition static")
        } else {
            XCTAssertNotEqual(first, second, "An active loader should animate")
        }
        window.isHidden = true
    }

    func testScreenLoadingLayoutsAndCompletion() async throws {
        let sizes = [CGSize(width: 320, height: 568), CGSize(width: 568, height: 320), CGSize(width: 1194, height: 834)]
        for screen in ["main", "map", "quests", "rewards", "wardrobe", "album"] {
            for size in sizes {
                let repository = SuspendedProfileRepository()
                let started = expectation(description: "\(screen) starts loading")
                repository.onLoad = { started.fulfill() }
                let view = screenView(screen, repository: repository)
                    .frame(width: size.width, height: size.height)
                    .ignoresSafeArea()
                let controller = UIHostingController(rootView: view)
                let window = UIWindow(frame: CGRect(origin: .zero, size: size))
                window.rootViewController = controller
                window.makeKeyAndVisible()
                controller.view.frame = CGRect(origin: .zero, size: size)
                await fulfillment(of: [started], timeout: 3)
                try await Task.sleep(for: .milliseconds(100))
                capture(controller, size: size, name: "loading-\(screen)")
                XCTAssertEqual(repository.loadCount, 1, "Changing the loading branch must not restart its task")
                repository.finish(.success(makeProfile(quests: [])))
                try await Task.sleep(for: .milliseconds(100))
                capture(controller, size: size, name: "loaded-\(screen)")
                XCTAssertEqual(repository.loadCount, 1)
                window.isHidden = true
            }
        }
    }

    func testLoadingViewFitsSmallAreasAndSupportsPausedScenes() throws {
        for size in [CGSize(width: 80, height: 60), CGSize(width: 320, height: 568), CGSize(width: 568, height: 320)] {
            let view = GameLoadingView()
                .environment(\.scenePhase, .background)
                .frame(width: size.width, height: size.height)
                .background(GameDesign.cream)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            let image = try XCTUnwrap(renderer.uiImage)
            XCTAssertEqual(image.size, size)
            let attachment = XCTAttachment(image: image)
            attachment.name = "loading-paused-\(Int(size.width))x\(Int(size.height))"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    func testScreenInitialErrorLayouts() async throws {
        let size = CGSize(width: 320, height: 568)
        for screen in ["main", "map", "quests", "rewards", "wardrobe", "album"] {
            let repository = SuspendedProfileRepository()
            let started = expectation(description: "\(screen) error request")
            repository.onLoad = { started.fulfill() }
            let controller = UIHostingController(rootView: screenView(screen, repository: repository))
            let window = UIWindow(frame: CGRect(origin: .zero, size: size))
            window.rootViewController = controller
            window.makeKeyAndVisible()
            controller.view.frame = CGRect(origin: .zero, size: size)
            await fulfillment(of: [started], timeout: 3)
            repository.finish(.failure(LoadingTestError.offline))
            try await Task.sleep(for: .milliseconds(100))
            capture(controller, size: size, name: "error-\(screen)")
            XCTAssertEqual(repository.loadCount, 1)
            window.isHidden = true
        }
    }

    func testLeavingScreensCancelsTheirLoadingTask() async throws {
        for screen in ["main", "map", "quests", "rewards", "wardrobe", "album"] {
            let repository = SuspendedProfileRepository()
            let started = expectation(description: "\(screen) cancellable request")
            repository.onLoad = { started.fulfill() }
            let controller = UIHostingController(rootView: screenView(screen, repository: repository))
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 568))
            window.rootViewController = controller
            window.makeKeyAndVisible()
            await fulfillment(of: [started], timeout: 3)
            window.rootViewController = UIViewController()
            try await Task.sleep(for: .milliseconds(100))
            repository.finish(.success(nil))
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertTrue(repository.wasCancelled, screen)
            window.isHidden = true
        }
    }

    private func rgbaPixel(in image: CGImage, x: Int, y: Int) throws -> [UInt8] {
        let crop = try XCTUnwrap(image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)))
        var rgba = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(data: &rgba, width: 1, height: 1, bitsPerComponent: 8,
                                             bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return rgba
    }

    private func makeModel(_ repository: SuspendedProfileRepository) -> MainViewModel {
        MainViewModel(profileRepository: repository, gameConfigRepository: StaticGameConfigRepository(quests: []),
                      eventBus: AppEventBus(), router: AppRouter())
    }

    private func screenView(_ screen: String, repository: SuspendedProfileRepository) -> AnyView {
        let events = AppEventBus()
        switch screen {
        case "main": return AnyView(MainView(viewModel: makeModel(repository)))
        case "map": return AnyView(MapView(profileRepository: repository, mapConfigRepository: StaticGameConfigRepository(quests: []), eventBus: events))
        case "quests": return AnyView(QuestsView(profileRepository: repository, eventBus: events))
        case "rewards": return AnyView(RewardsView(profileRepository: repository, rewardCatalogRepository: StaticRewardCatalogRepository(rewards: []), eventBus: events, router: AppRouter(), foodLogRepository: repository))
        case "wardrobe": return AnyView(WardrobeView(profileRepository: repository, equipItemUseCase: LoadingEquipUseCase(), eventBus: events))
        default: return AnyView(StickerAlbumView(profileRepository: repository, eventBus: events))
        }
    }

    private func capture<V: View>(_ controller: UIHostingController<V>, size: CGSize, name: String) {
        controller.view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            controller.view.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "\(name)-\(Int(size.width))x\(Int(size.height))"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

private struct LoadingNavigationHost: View {
    let container: AppDependencyContainer
    @ObservedObject var router: AppRouter

    var body: some View {
        NavigationStack(path: $router.path) {
            RootFlowView(container: container)
                .navigationDestination(for: AppRoute.self) { route in
                    switch route {
                    case .map:
                        MapView(profileRepository: container.profileRepository,
                                mapConfigRepository: container.gameConfigRepository, eventBus: container.eventBus)
                    case .quests:
                        QuestsView(profileRepository: container.profileRepository, eventBus: container.eventBus)
                    case .wardrobe:
                        WardrobeView(profileRepository: container.profileRepository,
                                     equipItemUseCase: container.equipItemUseCase, eventBus: container.eventBus)
                    default:
                        Text("Details")
                    }
                }
        }
    }
}

private enum LoadingTestError: Error { case offline }

@MainActor
private final class SuspendedProfileRepository: ProfileRepository, FoodLogRepository {
    var onLoad: (() -> Void)?
    private var continuation: CheckedContinuation<ChildProfile?, Error>?
    private(set) var loadCount = 0
    private(set) var wasCancelled = false
    private(set) var savedProfiles: [ChildProfile] = []

    func loadProfile() async throws -> ChildProfile? {
        loadCount += 1
        let profile = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<ChildProfile?, Error>) in
            self.continuation = continuation
            onLoad?()
        }
        wasCancelled = Task.isCancelled
        return profile
    }

    func finish(_ result: Result<ChildProfile?, Error>) {
        let pending = continuation
        continuation = nil
        pending?.resume(with: result)
    }

    func saveProfile(_ profile: ChildProfile) async throws { savedProfiles.append(profile) }
    func fetchEntries() async throws -> [FoodLogEntry] { [] }
    func addEntry(_ entry: FoodLogEntry) async throws {}
}

private struct LoadingEquipUseCase: EquipItemUseCase {
    func equip(itemID: WardrobeItemID) async throws -> ChildProfile { makeProfile() }
}

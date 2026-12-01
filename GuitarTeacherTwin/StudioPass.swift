import StoreKit
import SwiftUI

@MainActor @Observable final class StudioPass {
    static let productID = "com.taozhi.GuitarTeacherTwin.studiopass"
    enum Notice { case none, unavailable, failed, pending, restored, noPurchase }
    private(set) var unlocked = false
    private(set) var product: Product?
    private(set) var busy = false
    private(set) var notice = Notice.none
    @ObservationIgnored private var observer: Task<Void, Never>?
    @ObservationIgnored private var refreshID = 0

    func start() async {
        if observer == nil {
            observer = Task { [weak self] in
                for await result in StoreKit.Transaction.updates {
                    guard let self else { return }
                    if case .verified(let transaction) = result, transaction.productID == Self.productID {
                        await self.refresh()
                        await transaction.finish()
                    }
                }
            }
        }
        await refresh()
    }

    func refresh() async {
        refreshID += 1
        let ticket = refreshID
        var active = false
        for await result in StoreKit.Transaction.currentEntitlements {
            if case .verified(let transaction) = result, transaction.productID == Self.productID, transaction.revocationDate == nil { active = true }
        }
        if ticket == refreshID { unlocked = active }
    }

    func load() async {
        guard !busy else { return }
        notice = .none
        do {
            product = try await Product.products(for: [Self.productID]).first
            if product == nil { notice = .unavailable }
        } catch { notice = .unavailable }
    }

    func purchase() async {
        guard !busy, let product else { return }
        busy = true
        notice = .none
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await refresh()
                await transaction.finish()
            case .success(.unverified): notice = .failed
            case .pending: notice = .pending
            case .userCancelled: break
            @unknown default: notice = .failed
            }
        } catch { notice = .failed }
    }

    func restore() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await AppStore.sync()
            await refresh()
            notice = unlocked ? .restored : .noPurchase
        } catch { notice = .failed }
    }
}

struct PassView: View {
    @Environment(StudioPass.self) private var pass
    @Environment(\.studioLanguage) private var l
    var body: some View {
        SheetCanvas {
            SheetHeader(section: "Fretroom")
            VStack(alignment: .leading, spacing: 7) {
                Kicker(text: l("For teachers", "教师工作室", "교사 스튜디오")).foregroundStyle(Ink.clay)
                Text("Studio Pass").font(.editorial(39))
                Text(l("Build a separate twin and course for each teaching style or student group.", "为不同的教学风格或学生小组建立专属分身和课程。", "수업 스타일이나 학생 그룹마다 별도의 트윈과 코스를 만드세요.")).foregroundStyle(Ink.muted)
            }
            Panel {
                VStack(alignment: .leading, spacing: 12) {
                    Label(l("Free studio", "免费工作室", "무료 스튜디오"), systemImage: "guitars").font(.headline)
                    Text(l("One custom twin and one original course. Practice, export your course, and receive as many assignments as you like.", "可创建一位自定义老师和一套原创课程，练习、导出这套课程和接收作业均免费。", "맞춤 트윈 한 명과 직접 만든 코스 하나를 제공합니다. 연습, 해당 코스 내보내기, 받은 과제 이용은 무료예요.")).font(.subheadline)
                    Divider()
                    Label(l("Studio Pass · one-time purchase", "Studio Pass · 一次购买", "Studio Pass · 일회성 구매"), systemImage: "square.stack.3d.up").font(.headline)
                    Text(l("Create twins and courses for multiple classes. Keep each class’s assignments and returned reviews together. Students open every shared pack for free.", "可为不同班级创建多位分身和多套课程，按课程归集作业及学生交回的讲评。学生免费打开所有分享课程。", "여러 반의 트윈과 코스를 만들고 과제와 제출 기록을 코스별로 모으세요. 학생은 공유받은 모든 코스를 무료로 열 수 있어요.")).font(.subheadline)
                }
            }
            if pass.unlocked {
                Label(l("Studio Pass is active", "Studio Pass 已解锁", "Studio Pass 사용 중"), systemImage: "checkmark.seal.fill").foregroundStyle(Ink.forest)
            } else if let product = pass.product {
                StudioButton(title: l("Unlock for ", "解锁 · ", "잠금 해제 · ") + product.displayPrice, icon: "lock.open") { Task { await pass.purchase() } }
                    .disabled(pass.busy)
            } else if pass.notice == .none { ProgressView() }
            if let message { Text(message).font(.footnote).foregroundStyle(Ink.muted) }
            if pass.notice == .unavailable { StudioButton(title: l("Reload store", "重新载入商店", "스토어 다시 불러오기"), filled: false) { Task { await pass.load() } } }
            Button(l("Restore purchases", "恢复购买", "구매 복원")) { Task { await pass.restore() } }.disabled(pass.busy).buttonStyle(.plain)
        }.task { await pass.load() }
    }

    private var message: String? {
        switch pass.notice {
        case .none: nil
        case .unavailable: l("Store pricing is unavailable in this build or storefront. Your free studio is ready to use.", "当前版本或商店暂时无法提供价格，可以继续使用免费工作室。", "현재 빌드 또는 스토어에서 가격을 불러올 수 없어요. 무료 스튜디오는 이용할 수 있어요.")
        case .failed: l("The store could not verify this purchase. Try again or restore purchases.", "商店未能验证购买。请重试或恢复购买。", "구매를 확인할 수 없어요. 다시 시도하거나 구매를 복원하세요.")
        case .pending: l("Purchase is awaiting approval.", "购买正在等待批准。", "구매 승인 대기 중이에요.")
        case .restored: l("Purchase restored.", "购买已恢复。", "구매를 복원했어요.")
        case .noPurchase: l("No Studio Pass was found for this Apple Account.", "此 Apple 账户没有可恢复的 Studio Pass。", "이 Apple 계정에서 복원할 Studio Pass가 없어요.")
        }
    }
}

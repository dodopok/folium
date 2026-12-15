import SwiftUI
import SwiftData
import Charts

struct DayLeaves: Identifiable {
    var date: Date
    var leaves: Int
    var id: Date { date }
}

/// A parte de jogo: nível da casa, missões da semana, selos e o que aconteceu.
struct JourneyView: View {
    @Query private var houses: [Household]
    @Query(sort: \Activity.date, order: .reverse) private var activities: [Activity]
    @Query private var books: [Book]
    @Query private var issues: [ComicIssue]
    @State private var showSettings = false
    @State private var ringShown = false

    private var house: Household? { houses.first }
    private let stampColumns = [GridItem(.adaptive(minimum: 96), spacing: 10)]

    private var lastDays: [DayLeaves] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return (0..<14).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let total = activities
                .filter { calendar.isDate($0.date, inSameDayAs: day) }
                .reduce(0) { $0 + $1.leaves }
            return DayLeaves(date: day, leaves: total)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    levelCard
                    missionsCard
                    stampsCard
                    decorCard
                    chartCard
                    activityCard
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .cozyScreen()
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showSettings) { SettingsView() }
            .onAppear {
                withAnimation(.spring(response: 0.9, dampingFraction: 0.7).delay(0.15)) { ringShown = true }
            }
        }
    }

    private var header: some View {
        HStack {
            Text("Jornada").font(Theme.title(28))
            Spacer()
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
            }
            .buttonStyle(RoundIconStyle())
            .accessibilityLabel("Ajustes")
        }
        .padding(.top, 12)
    }

    private var levelCard: some View {
        let progress = house?.levelProgress ?? 0
        return HStack(spacing: 18) {
            ZStack {
                Circle().stroke(Theme.line, lineWidth: 10)
                Circle()
                    .trim(from: 0, to: ringShown ? max(0.02, progress) : 0)
                    .stroke(
                        AngularGradient(colors: [Theme.sage, Theme.amber, Theme.sage], center: .center),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.spring(response: 0.8, dampingFraction: 0.7), value: progress)
                VStack(spacing: 0) {
                    Text("\(house?.level ?? 1)")
                        .font(Theme.title(34, .bold))
                        .contentTransition(.numericText())
                    Text("nível").font(Theme.text(11, .semibold)).foregroundStyle(Theme.muted)
                }
            }
            .frame(width: 104, height: 104)

            VStack(alignment: .leading, spacing: 6) {
                Text(house?.levelName ?? "").font(Theme.title(20))
                LeafChip(leaves: house?.leaves ?? 0)
                Text("Faltam \(100 - (house?.leaves ?? 0) % 100) folhas para o próximo nível.")
                    .font(Theme.text(13))
                    .foregroundStyle(Theme.muted)
            }
        }
        .cozyCard()
    }

    private var missionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "Missões da semana", detail: "renovam na segunda")
            ForEach(Mission.weekly) { mission in
                let done = min(mission.target, mission.progress(in: activities))
                let complete = done >= mission.target
                HStack(spacing: 12) {
                    Image(systemName: complete ? "checkmark.circle.fill" : mission.kind.symbol)
                        .font(.system(size: 20))
                        .foregroundStyle(complete ? Theme.sage : Theme.amber)
                        .frame(width: 28)
                        .contentTransition(.symbolEffect(.replace))
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(mission.title)
                                .font(Theme.text(15, .semibold))
                                .strikethrough(complete, color: Theme.muted)
                            Spacer()
                            Label("+\(mission.reward)", systemImage: "leaf.fill")
                                .font(Theme.text(12, .bold))
                                .foregroundStyle(Theme.sage)
                        }
                        ProgressView(value: Double(done), total: Double(mission.target))
                            .tint(complete ? Theme.sage : Theme.amber)
                            .animation(.spring, value: done)
                        Text("\(done) de \(mission.target)").font(Theme.text(11)).foregroundStyle(Theme.muted)
                    }
                }
            }
        }
        .cozyCard()
    }

    private var stampsCard: some View {
        let stamps = Stamp.all(books: books, issues: issues, activities: activities)
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "Selos", detail: "\(stamps.filter(\.earned).count) de \(stamps.count)")
            LazyVGrid(columns: stampColumns, spacing: 10) {
                ForEach(stamps) { stamp in
                    VStack(spacing: 6) {
                        Image(systemName: stamp.symbol)
                            .font(.system(size: 24))
                            .foregroundStyle(stamp.earned ? Theme.bg : Theme.muted.opacity(0.5))
                            .frame(width: 54, height: 54)
                            .background(stamp.earned ? Theme.amber : Theme.line.opacity(0.5), in: Circle())
                            .overlay(
                                Circle().strokeBorder(
                                    stamp.earned ? Theme.cream.opacity(0.7) : Theme.line,
                                    style: StrokeStyle(lineWidth: 2, dash: stamp.earned ? [] : [3, 3])
                                )
                            )
                            .symbolEffect(.bounce, value: stamp.earned)
                        Text(stamp.title)
                            .font(Theme.text(12, .bold))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(stamp.earned ? Theme.cream : Theme.muted)
                        Text(stamp.detail)
                            .font(Theme.text(10))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(Theme.muted.opacity(0.8))
                            .lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, minHeight: 118, alignment: .top)
                }
            }
        }
        .cozyCard()
    }

    private var decorCard: some View {
        let level = house?.level ?? 1
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "Enfeites da estante")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(Decor.all) { decor in
                        VStack(spacing: 4) {
                            Text(decor.emoji)
                                .font(.system(size: 34))
                                .grayscale(level >= decor.level ? 0 : 1)
                                .opacity(level >= decor.level ? 1 : 0.3)
                            Text(level >= decor.level ? decor.name : "Nível \(decor.level)")
                                .font(Theme.text(10, .semibold))
                                .foregroundStyle(Theme.muted)
                        }
                        .frame(width: 74)
                    }
                }
            }
            Text("Na estante, toque no + ao fim de uma prateleira para decorar.")
                .font(Theme.text(12))
                .foregroundStyle(Theme.muted)
        }
        .cozyCard()
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "Últimas duas semanas")
            Chart(lastDays) { day in
                BarMark(
                    x: .value("Dia", day.date, unit: .day),
                    y: .value("Folhas", day.leaves)
                )
                .foregroundStyle(Theme.amber)
                .cornerRadius(4)
            }
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: 3)) { _ in
                    AxisValueLabel(format: .dateTime.day().month(.narrow))
                        .foregroundStyle(Theme.muted)
                }
            }
            .frame(height: 120)
        }
        .cozyCard()
    }

    private var activityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "O que aconteceu")
            if activities.isEmpty {
                Text("Nada ainda. A primeira lombada abre o diário.")
                    .font(Theme.text(14))
                    .foregroundStyle(Theme.muted)
            }
            ForEach(activities.prefix(12)) { activity in
                HStack(spacing: 12) {
                    Image(systemName: activity.kind.symbol)
                        .foregroundStyle(Theme.amber)
                        .frame(width: 26)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(activity.text).font(Theme.text(14, .semibold)).lineLimit(2)
                        Text(activity.date, format: .relative(presentation: .named))
                            .font(Theme.text(12))
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    Text("+\(activity.leaves)").font(Theme.text(13, .bold)).foregroundStyle(Theme.sage)
                }
            }
        }
        .cozyCard()
    }
}

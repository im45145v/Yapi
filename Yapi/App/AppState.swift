import SwiftUI
import Combine

class AppState: ObservableObject {
    @Published var currentTaskTitle: String = "No tasks"
    @Published var nextTaskTitle: String?
    @Published var showingReturnCard: Bool = false
    @Published var lastOpenedDate: Date = Date()
    @Published var activeFocusSession: FocusSession?
    
    // Track when user last opened the app for return-after-absence logic
    private let lastOpenedKey = "yapi.lastOpened"
    
    init() {
        loadLastOpened()
        checkForReturnFlow()
    }
    
    func updateCurrentTask(_ title: String) {
        currentTaskTitle = title.isEmpty ? "No tasks" : title
    }
    
    func markAppOpened() {
        let now = Date()
        UserDefaults.standard.set(now, forKey: lastOpenedKey)
        lastOpenedDate = now
        checkForReturnFlow()
    }
    
    private func loadLastOpened() {
        if let date = UserDefaults.standard.object(forKey: lastOpenedKey) as? Date {
            lastOpenedDate = date
        }
    }
    
    private func checkForReturnFlow() {
        // If more than 2 days since last open, show welcome-back flow
        let daysSinceLastOpen = Calendar.current.dateComponents([.day], from: lastOpenedDate, to: Date()).day ?? 0
        showingReturnCard = daysSinceLastOpen >= 2
    }
}

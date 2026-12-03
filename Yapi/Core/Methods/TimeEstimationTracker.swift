import Foundation
import SwiftData

/// Tracks time estimation practice for time blindness support
enum TimeEstimationTracker {
    
    struct EstimateRecord {
        let estimated: Int  // minutes
        let actual: Int     // minutes
        let date: Date
        
        var ratio: Double {
            guard estimated > 0 else { return 1.0 }
            return Double(actual) / Double(estimated)
        }
    }
    
    struct WeeklyInsight {
        let averageRatio: Double
        let totalEstimates: Int
        let encouragement: String
        
        var ratioText: String {
            if averageRatio < 0.7 {
                return "usually quicker than expected"
            } else if averageRatio < 1.3 {
                return "pretty close"
            } else {
                return "usually longer than expected"
            }
        }
    }
    
    /// Gather completed tasks with both estimated and actual times
    static func gatherRecords(from tasks: [TaskItem], weeks: Int = 1) -> [EstimateRecord] {
        let cutoff = Date().addingTimeInterval(TimeInterval(-weeks * 7 * 86400))
        return tasks.compactMap { task -> EstimateRecord? in
            guard task.completed,
                  task.estimatedMinutes > 0,
                  task.actualMinutes > 0,
                  let recordedAt = task.estimateRecordedAt,
                  recordedAt >= cutoff
            else { return nil }
            
            return EstimateRecord(
                estimated: task.estimatedMinutes,
                actual: task.actualMinutes,
                date: recordedAt
            )
        }
    }
    
    /// Generate a gentle weekly insight
    static func weeklyInsight(from records: [EstimateRecord]) -> WeeklyInsight? {
        guard !records.isEmpty else { return nil }
        
        let ratios = records.map { $0.ratio }
        let avgRatio = ratios.reduce(0, +) / Double(ratios.count)
        
        let encouragements = [
            "You're learning your own rhythm. That's what this is for.",
            "Every guess teaches you something. Keep going.",
            "You're building your own sense of time. Nice work.",
            "These guesses are practice. You're doing great.",
            "Your time sense is sharpening. That's the point."
        ]
        
        return WeeklyInsight(
            averageRatio: avgRatio,
            totalEstimates: records.count,
            encouragement: encouragements.randomElement() ?? encouragements[0]
        )
    }
}

package com.watchbridge.health

/** A clustered sleep session with its start time, end time, and total asleep duration in seconds. */
data class SleepSession(
    val start: Long,
    val end: Long,
    val asleepSeconds: Long,
    val segments: Int = 1
) {
    companion object {
        /** Shifts sleep end timestamps by +6h (18:00 cutoff) so last night belongs to today. */
        const val DAY_SHIFT_S = 6 * 3600L

        /** Gaps up to 2 hours merge brief wakeups into the same sleep session; longer gaps stay separate. */
        const val MAX_MERGE_GAP_S = 2 * 3600L

        fun cluster(records: List<HealthRecord>): List<SleepSession> {
            val sorted = records
                .filter { it.type == HealthType.SLEEP && it.end > it.start }
                .sortedWith(compareBy<HealthRecord>({ it.start }, { it.end }))
            if (sorted.isEmpty()) return emptyList()

            val sessions = mutableListOf<SleepSession>()
            var sessionStart = sorted[0].start
            var sessionEnd = sorted[0].end
            var asleep = sorted[0].end - sorted[0].start
            var segments = 1

            for (i in 1 until sorted.size) {
                val record = sorted[i]
                if (record.start - sessionEnd <= MAX_MERGE_GAP_S) {
                    val effectiveStart = maxOf(record.start, sessionEnd)
                    if (record.end > effectiveStart) {
                        asleep += record.end - effectiveStart
                    }
                    sessionEnd = maxOf(sessionEnd, record.end)
                    segments++
                } else {
                    sessions.add(SleepSession(sessionStart, sessionEnd, asleep, segments))
                    sessionStart = record.start
                    sessionEnd = record.end
                    asleep = record.end - record.start
                    segments = 1
                }
            }
            sessions.add(SleepSession(sessionStart, sessionEnd, asleep, segments))
            return sessions
        }

        fun primarySession(sessions: List<SleepSession>): SleepSession? =
            sessions.maxWithOrNull(compareBy<SleepSession>({ it.asleepSeconds }, { it.end }))

        fun primary(records: List<HealthRecord>): SleepSession? =
            primarySession(cluster(records))
    }
}

package dev.goodmood.app

import android.content.Context
import android.database.sqlite.SQLiteDatabase

object InsightReminderEligibility {
    fun hasMatch(context: Context, day: String): Boolean {
        return try {
            if (!day.matches(Regex("\\d{4}-\\d{2}-\\d{2}"))) return false
            val dismissalDay = "${day.substring(0, 4).toInt()}-${day.substring(5, 7).toInt()}-${day.substring(8, 10).toInt()}"
            val dismissals = context.getDatabasePath("insight_dismissals.db")
            if (dismissals.exists()) {
                SQLiteDatabase.openDatabase(dismissals.path, null, SQLiteDatabase.OPEN_READONLY).use { db ->
                    db.rawQuery("PRAGMA user_version", null).use { cursor ->
                        if (!cursor.moveToFirst() || cursor.getInt(0) != 1) return false
                    }
                    db.rawQuery("SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'dismissals'", null).use { cursor ->
                        if (!cursor.moveToFirst() ||
                            cursor.getString(0) != "CREATE TABLE dismissals (day TEXT PRIMARY KEY NOT NULL)" ||
                            cursor.moveToNext()) return false
                    }
                    db.rawQuery("SELECT 1 FROM dismissals WHERE day = ? LIMIT 1", arrayOf(dismissalDay)).use { cursor ->
                        if (cursor.moveToFirst()) return false
                    }
                }
            }
            val query = context.assets.open("flutter_assets/assets/insight_match.sql")
                .bufferedReader().use { it.readText() }
            val entries = context.getDatabasePath("entries.db")
            if (!entries.exists()) return false
            SQLiteDatabase.openDatabase(entries.path, null, SQLiteDatabase.OPEN_READONLY).use { db ->
                db.rawQuery("$query SELECT 1 FROM matched_insight", arrayOf(day, day)).use { cursor ->
                    cursor.moveToFirst()
                }
            }
        } catch (_: Exception) {
            false
        }
    }
}

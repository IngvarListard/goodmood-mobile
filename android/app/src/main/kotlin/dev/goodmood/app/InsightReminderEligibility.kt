package dev.goodmood.app

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import java.text.SimpleDateFormat
import java.util.Locale

object InsightReminderEligibility {
    private const val SCHEMA_VERSION = 16
    private val dayPattern = Regex("\\d{4}-\\d{2}-\\d{2}")

    private fun validDay(day: String): Boolean {
        if (!dayPattern.matches(day)) return false
        return try {
            SimpleDateFormat("yyyy-MM-dd", Locale.US).apply { isLenient = false }.parse(day) != null
        } catch (_: Exception) {
            false
        }
    }

    private fun matchQuery(context: Context): String? {
        return try {
            context.assets.open("flutter_assets/assets/insight_match.sql")
                .bufferedReader(Charsets.UTF_8)
                .use { it.readText() }
                .trim()
                .removeSuffix(";")
        } catch (_: Exception) {
            null
        }
    }

    private fun schemaSupported(db: SQLiteDatabase): Boolean {
        db.rawQuery("PRAGMA user_version", null).use { cursor ->
            return cursor.moveToFirst() && cursor.getLong(0) == SCHEMA_VERSION.toLong()
        }
    }

    /**
     * Read-only check used by the background reminder receiver.
     *
     * Executes the shared matching asset with its two binds: local day
     * (`yyyy-MM-dd`) and current UTC epoch seconds. The asset returns only
     * visible exact matches for the latest active actual entry, excluding
     * near matches, missing ratings, legacy labels, block/card hides and
     * trashed rows. It selects no text and writes nothing, so a background
     * check never consumes a card exposure or moves rotation.
     *
     * Any missing asset/table, incompatible schema, lock or query error keeps
     * the slot silent.
     */
    fun hasMatch(context: Context, day: String, nowMillis: Long): Boolean {
        return try {
            if (!validDay(day)) return false
            val file = context.getDatabasePath("entries.db")
            if (!file.exists()) return false
            val query = matchQuery(context) ?: return false
            if (query.isEmpty()) return false
            SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READONLY).use { db ->
                if (!schemaSupported(db)) return false
                db.rawQuery(
                    query,
                    arrayOf(day, (nowMillis / 1000).toString()),
                ).use { cursor ->
                    return cursor.moveToFirst()
                }
            }
        } catch (_: Exception) {
            false
        }
    }
}

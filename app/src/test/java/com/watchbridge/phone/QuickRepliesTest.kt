package com.watchbridge.phone

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test

class QuickRepliesTest {

    @Test
    fun parsesTrimsDeduplicatesAndDropsBlanks() {
        val json = JSONObject().put(
            "items",
            JSONArray(listOf("  Hola  ", "", "   ", "Hola", "Ya voy", "Ya voy "))
        )
        assertEquals(listOf("Hola", "Ya voy"), PhoneLink.parseQuickReplies(json))
    }

    @Test
    fun enforcesMaxCountAndLength() {
        val longText = "a".repeat(120)
        val raw = (1..15).map { if (it == 1) longText else "Frase $it" }
        val parsed = PhoneLink.parseQuickReplies(JSONObject().put("items", JSONArray(raw)))
        assertEquals(12, parsed.size)
        assertEquals(80, parsed[0].length)
        assertEquals("Frase 12", parsed[11])
    }

    @Test
    fun fallsBackToDefaultsWhenEmptyOrMissing() {
        assertEquals(PhoneLink.DEFAULT_QUICK_REPLIES, PhoneLink.parseQuickReplies(JSONObject()))
        assertEquals(
            PhoneLink.DEFAULT_QUICK_REPLIES,
            PhoneLink.parseQuickReplies(JSONObject().put("items", JSONArray(listOf("", "   "))))
        )
    }
}

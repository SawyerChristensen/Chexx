package com.owlorchard.hexchess

import java.io.File
import java.util.Locale
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Test

/// The countries a player can represent, read from `Countries.json` in the app.
class CountryTests {
  /// The iOS project's own file, where the phone reads the asset made from it.
  @Before fun setUp() {
    Country.read = { File(repository(), "HexChess/Features/Profile/Countries.json").readText() }
  }

  private fun repository(): File =
    System.getProperty("hexchess.repo")?.let { File(it) }?.takeIf { File(it, "Package.swift").exists() }
      ?: generateSequence(File("").absoluteFile) { it.parentFile }.first { File(it, "Package.swift").exists() }

  /// The 224 that 1.x listed in code, so nobody's chosen country has gone missing.
  @Test fun testTheAppCarriesEveryCountry1xOffered() {
    assertEquals(224, Country.all.size)
    assertEquals("a country is listed twice", 224, Country.all.map { it.code }.toSet().size)
    for (code in listOf("US", "DE", "FR", "GB", "JP", "BR", "IN", "CN", "VA", "EH")) {
      assertNotNull("no $code", Country.withCode(code))
    }
  }

  @Test fun testEveryCountryHasAFlagAndAName() {
    for (country in Country.all) {
      assertEquals(country.code, 2, country.emoji.codePointCount(0, country.emoji.length))
      assertNotEquals("the system has no name for ${country.code}", country.code, country.localizedName)
    }
    assertEquals("🇺🇸", Country.withCode("US")?.emoji)
  }

  /// A name ends in its flag, after a space; a player with no flag, or who chose none, is their
  /// name alone.
  @Test fun testANameEndsInItsFlag() {
    assertEquals("Sam 🇳🇿", Country.name("Sam", withFlagOf = "NZ"))
    assertEquals("Sam", Country.name("Sam", withFlagOf = ""))
    assertEquals("Sam", Country.name("Sam", withFlagOf = Country.noFlag.code))
  }

  /// The game-over card takes the flag off again: the name, and the flag on its own.
  @Test fun testANameSplitsFromItsFlag() {
    assertEquals("Sam", Country.split("Sam 🇳🇿").name)
    assertEquals("🇳🇿", Country.split("Sam 🇳🇿").flag)
    assertEquals("Sawyolo The Great", Country.split("Sawyolo The Great 🇺🇸").name)
    assertEquals("Sam", Country.split("Sam").name)
    assertNull(Country.split("Sam").flag)
    assertNull("no space, so the flag is part of the name", Country.split("Sam🇳🇿").flag)
    assertNull("a flag alone is all there is to the name", Country.split(" 🇳🇿").flag)
    assertNull(Country.split("Sam 😀").flag)
  }

  @Test fun testTheDevicesRegionNamesItsCountry() {
    assertEquals("NZ", Country.ofDevice(Locale.forLanguageTag("en-NZ"))?.code)
    // The language says nothing of the country: only the region does.
    assertEquals("PL", Country.ofDevice(Locale.forLanguageTag("en-PL"))?.code)
    // A region that is no one country, and none at all.
    assertNull(Country.ofDevice(Locale.forLanguageTag("es-419")))
    assertNull(Country.ofDevice(Locale.forLanguageTag("eo")))
  }

  @Test fun testThePickerListsThemByName() {
    val names = Country.sortedByName.map { it.localizedName }
    assertEquals(names.sorted(), names)
    assertEquals(Country.all.size, Country.sortedByName.size)
  }
}

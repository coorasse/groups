import { Controller } from "@hotwired/stimulus"

export default class ReservationPriceController extends Controller {
  static targets = ["adultsCount", "kidsCount", "guidedTourOnlyAdults", "priceToPay", "suggestedPrice", "priceBreakdown"]
  static values = {
    adultPrice: Number,
    kidPrice: Number,
    adultGuidedTourPrice: Number,
    adultLabel: { type: String, default: "adults" },
    guidedTourLabel: { type: String, default: "guided tour only" },
    kidLabel: { type: String, default: "kids" },
    currency: { type: String, default: "€" },
    persisted: Boolean
  }

  connect() {
    this.overridden = false
    // Opening the form must not overwrite the price already stored on an
    // existing reservation.
    this.update(!this.persistedValue)
  }

  markOverridden() {
    this.overridden = true
  }

  useComputed() {
    this.overridden = false
    this.update(true)
  }

  recalculate() {
    this.update(this.fillsAutomatically)
  }

  // The price of an existing reservation is recomputed server side as soon as
  // one of the counts changes, so the field has to follow along; on a new
  // reservation a manually typed price is kept instead.
  get fillsAutomatically() {
    return this.persistedValue || !this.overridden
  }

  update(fill) {
    const adults = this.intValue(this.adultsCountTarget)
    const kids = this.intValue(this.kidsCountTarget)
    const guidedTourOnly = this.hasGuidedTourOnlyAdultsTarget ? this.intValue(this.guidedTourOnlyAdultsTarget) : 0

    const guidedTourAdults = Math.min(guidedTourOnly, adults)
    const fullPriceAdults = adults - guidedTourAdults

    const price = fullPriceAdults * this.adultPriceValue +
      guidedTourAdults * this.adultGuidedTourPriceValue +
      kids * this.kidPriceValue

    if (this.hasSuggestedPriceTarget) this.suggestedPriceTarget.textContent = this.format(price)
    if (this.hasPriceBreakdownTarget) {
      this.priceBreakdownTarget.textContent = this.breakdown(fullPriceAdults, guidedTourAdults, kids)
    }

    if (fill && this.hasPriceToPayTarget) {
      this.priceToPayTarget.value = price.toFixed(2)
    }
  }

  breakdown(fullPriceAdults, guidedTourAdults, kids) {
    const parts = [
      [fullPriceAdults, this.adultPriceValue, this.adultLabelValue],
      [kids, this.kidPriceValue, this.kidLabelValue],
      [guidedTourAdults, this.adultGuidedTourPriceValue, this.guidedTourLabelValue]
    ]

    return parts
      .filter(([count]) => count > 0)
      .map(([count, unitPrice, label]) => `${count} ${label} × ${this.format(unitPrice)}`)
      .join(" + ")
  }

  intValue(element) {
    const value = parseInt(element.value, 10)
    return Number.isNaN(value) ? 0 : value
  }

  format(value) {
    return `${value.toFixed(2)} ${this.currencyValue}`
  }
}

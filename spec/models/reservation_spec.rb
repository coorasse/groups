require "rails_helper"

RSpec.describe Reservation do
  it "has a valid factory" do
    expect(build(:reservation)).to be_valid
  end

  it "broadcasts a Turbo refresh to its own stream when it is updated" do
    reservation = create(:reservation, status: :requested)

    expect(Turbo::StreamsChannel).to receive(:broadcast_refresh_later_to)
      .with(reservation, hash_including(:request_id))

    reservation.update!(status: :confirmed)
  end

  it "defaults to the confirmed status" do
    expect(Reservation.new.status).to eq("confirmed")
  end

  it "generates a non-guessable token on creation" do
    reservation = create(:reservation)

    expect(reservation.token).to be_present
    expect(create(:reservation).token).not_to eq(reservation.token)
  end

  describe "public booking context" do
    it "requires the data processing consent" do
      expect(build(:reservation, data_processing_authorized: false).valid?(:public_booking)).to be(false)
    end

    it "requires a phone number" do
      expect(build(:reservation, phone: "", data_processing_authorized: true).valid?(:public_booking)).to be(false)
    end

    it "is valid with consent and phone" do
      expect(build(:reservation, phone: "123", data_processing_authorized: true).valid?(:public_booking)).to be(true)
    end

    it "does not require consent in the default context" do
      expect(build(:reservation, data_processing_authorized: false)).to be_valid
    end

    it "requires at least one adult" do
      reservation = build(:reservation, adults_count: 0, kids_count: 1, phone: "123", data_processing_authorized: true)

      expect(reservation.valid?(:public_booking)).to be(false)
    end

    it "does not require an adult in the default context" do
      expect(build(:reservation, adults_count: 0, kids_count: 1)).to be_valid
    end

    it "rejects more than 100 adults" do
      reservation = build(:reservation, adults_count: 101, phone: "123", data_processing_authorized: true)

      expect(reservation.valid?(:public_booking)).to be(false)
    end

    it "rejects more than 100 kids" do
      reservation = build(:reservation, kids_count: 101, phone: "123", data_processing_authorized: true)

      expect(reservation.valid?(:public_booking)).to be(false)
    end

    it "allows up to 100 adults and kids" do
      reservation = build(:reservation, adults_count: 100, kids_count: 100, phone: "123", data_processing_authorized: true)

      expect(reservation.valid?(:public_booking)).to be(true)
    end

    it "treats a blank kids count as zero" do
      reservation = build(:reservation, adults_count: 2, kids_count: "", phone: "123", data_processing_authorized: true)

      expect(reservation.valid?(:public_booking)).to be(true)
      expect(reservation.kids_count).to eq(0)
    end
  end

  it "requires a full name" do
    expect(build(:reservation, full_name: nil)).not_to be_valid
  end

  it "capitalizes each word of the full name on save" do
    reservation = create(:reservation, full_name: "mARIO de   ROSSI")

    expect(reservation.full_name).to eq("Mario De Rossi")
  end

  it "is invalid without people" do
    expect(build(:reservation, adults_count: 0, kids_count: 0)).not_to be_valid
  end

  it "rejects more guided-tour-only adults than adults" do
    expect(build(:reservation, adults_count: 2, guided_tour_only_adults: 3)).not_to be_valid
  end

  it "rejects a malformed email" do
    expect(build(:reservation, email: "not-an-email")).not_to be_valid
  end

  it "allows a blank email" do
    expect(build(:reservation, email: "")).to be_valid
  end

  it "rejects a malformed tax code" do
    expect(build(:reservation, tax_code: "TOO-SHORT")).not_to be_valid
  end

  describe "group capacity (indicative only)" do
    let(:event) { create(:event, max_group_size: 5) }
    let(:group) { create(:group, event: event) }

    it "allows a reservation that exceeds the max group size" do
      expect(build(:reservation, group: group, adults_count: 4, kids_count: 2)).to be_valid
    end

    it "allows overbooking beyond the seats already taken" do
      create(:reservation, group: group, adults_count: 3, kids_count: 0)

      expect(build(:reservation, group: group, adults_count: 2, kids_count: 1)).to be_valid
    end
  end

  describe "#full_price_adults" do
    it "is the adults not doing the guided tour only, never negative" do
      expect(build(:reservation, adults_count: 3, guided_tour_only_adults: 1).full_price_adults).to eq(2)
      expect(build(:reservation, adults_count: 2, guided_tour_only_adults: 3).full_price_adults).to eq(0)
    end
  end

  describe "#computed_price" do
    # Guided-tour-only adults already hold an entry ticket, so they pay the
    # reduced guided-tour price instead of the full one. Kids always pay the
    # full kid price: the guided-tour-only count is about adults only.
    let(:event) { create(:event, adult_price: 25, kid_price: 12, adult_guided_tour_price: 5) }
    let(:group) { create(:group, event: event) }

    def price_for(adults:, guided_tour_only:, kids:)
      build(:reservation, group: group, adults_count: adults,
        guided_tour_only_adults: guided_tour_only, kids_count: kids).computed_price
    end

    it "charges every adult the full price when none is guided-tour only" do
      expect(price_for(adults: 3, guided_tour_only: 0, kids: 0)).to eq(75) # 3 * 25
    end

    it "charges the guided tour price to the guided-tour-only adults and the full price to the others" do
      expect(price_for(adults: 3, guided_tour_only: 1, kids: 0)).to eq(55) # 2 * 25 + 1 * 5
    end

    it "charges the guided tour price to every adult when they are all guided-tour only" do
      expect(price_for(adults: 3, guided_tour_only: 3, kids: 0)).to eq(15) # 3 * 5
    end

    it "adds the kids at full price, never at the guided tour price" do
      expect(price_for(adults: 2, guided_tour_only: 2, kids: 2)).to eq(34) # 2 * 5 + 2 * 12
    end

    it "combines regular adults, guided-tour-only adults and kids" do
      expect(price_for(adults: 3, guided_tour_only: 1, kids: 2)).to eq(79) # 2 * 25 + 1 * 5 + 2 * 12
    end

    it "charges the kids only when the reservation has no adult" do
      expect(price_for(adults: 0, guided_tour_only: 0, kids: 4)).to eq(48) # 4 * 12
    end

    it "never charges more guided tours than there are adults" do
      # An invalid combination still has to compute a sane price
      expect(price_for(adults: 2, guided_tour_only: 5, kids: 0)).to eq(10) # 2 * 5, not 5 * 5
    end

    it "charges every adult the full price when the event has no guided tour on sale" do
      event.update!(adult_guided_tour_price: 0)

      expect(price_for(adults: 3, guided_tour_only: 0, kids: 0)).to eq(75)
    end

    it "is zero without any person" do
      expect(price_for(adults: 0, guided_tour_only: 0, kids: 0)).to eq(0)
    end

    it "is zero when the reservation has no group yet" do
      expect(build(:reservation, group: nil).computed_price).to eq(0)
    end
  end

  describe "guided tour availability" do
    it "rejects guided-tour-only adults when the event has no guided tour price" do
      event = create(:event, adult_guided_tour_price: 0)
      reservation = build(:reservation, group: create(:group, event: event), adults_count: 2, guided_tour_only_adults: 1)

      expect(reservation).not_to be_valid
      expect(reservation.errors[:guided_tour_only_adults])
        .to include(I18n.t("activerecord.errors.models.reservation.attributes.guided_tour_only_adults.not_offered"))
    end

    it "accepts a reservation without guided-tour-only adults when the event has no guided tour price" do
      event = create(:event, adult_guided_tour_price: 0)

      expect(build(:reservation, group: create(:group, event: event), guided_tour_only_adults: 0)).to be_valid
    end

    it "accepts guided-tour-only adults when the event has a guided tour price" do
      event = create(:event, adult_guided_tour_price: 5)

      expect(build(:reservation, group: create(:group, event: event), adults_count: 2, guided_tour_only_adults: 2)).to be_valid
    end
  end

  describe "price_to_pay" do
    let(:event) { create(:event, adult_price: 25, kid_price: 12, adult_guided_tour_price: 5) }
    let(:group) { create(:group, event: event) }

    it "is filled with the computed price when left blank" do
      reservation = create(:reservation, group: group, adults_count: 2, guided_tour_only_adults: 0, kids_count: 0, price_to_pay: nil)

      expect(reservation.price_to_pay).to eq(50)
    end

    it "keeps a manually provided price" do
      reservation = create(:reservation, group: group, adults_count: 2, guided_tour_only_adults: 0, kids_count: 0, price_to_pay: 10)

      expect(reservation.price_to_pay).to eq(10)
    end

    it "is recomputed (overwritten) when the adults count changes" do
      reservation = create(:reservation, group: group, adults_count: 2, guided_tour_only_adults: 0, kids_count: 0, price_to_pay: 10)

      reservation.update!(adults_count: 3)

      # 3 adults * 25 = 75, overwriting the manual 10
      expect(reservation.price_to_pay).to eq(75)
    end

    it "is recomputed when the kids count changes" do
      reservation = create(:reservation, group: group, adults_count: 0, guided_tour_only_adults: 0, kids_count: 1, price_to_pay: 10)

      reservation.update!(kids_count: 2)

      expect(reservation.price_to_pay).to eq(24) # 2 kids * 12
    end

    it "reads a price typed the Italian way, comma included" do
      reservation = create(:reservation, group: group, price_to_pay: "1.234,50")

      expect(reservation.price_to_pay).to eq(1234.50)
    end

    it "still reads a price typed with a dot as the decimal separator" do
      reservation = create(:reservation, group: group, price_to_pay: "92.50")

      expect(reservation.price_to_pay).to eq(92.50)
    end

    it "is recomputed when the guided-tour-only count changes" do
      reservation = create(:reservation, group: group, adults_count: 2, guided_tour_only_adults: 0, kids_count: 0, price_to_pay: 10)

      reservation.update!(guided_tour_only_adults: 1)

      # 1 adult * 25 + 1 adult * 5 (guided tour only), overwriting the manual 10
      expect(reservation.price_to_pay).to eq(30)
    end

    it "keeps a manual price when the counts do not change" do
      reservation = create(:reservation, group: group, adults_count: 2, guided_tour_only_adults: 0, kids_count: 0, price_to_pay: 10)

      reservation.update!(notes: "aggiornata")

      expect(reservation.price_to_pay).to eq(10)
    end
  end

  describe "automatic notification" do
    let(:event) { create(:event, notify_days_before: 3) }

    it "marks a reservation as already notified when it comes in within the window" do
      group = create(:group, event: event, date: Date.current + 2)

      expect(create(:reservation, group: group)).to be_notified
    end

    it "leaves a reservation to be notified when it comes in before the window" do
      group = create(:group, event: event, date: Date.current + 10)

      expect(create(:reservation, group: group)).not_to be_notified
    end
  end
end

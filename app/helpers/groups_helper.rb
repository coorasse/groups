module GroupsHelper
  STATUS_TAG_CLASSES = {
    "open" => "is-info",
    "closed" => "is-warning",
    "completed" => "is-success",
    "cancelled" => "is-danger"
  }.freeze

  def group_status_label(status)
    t(status, scope: "groups.statuses")
  end

  def group_status_options
    Group.statuses.keys.map { |status| [ group_status_label(status), status ] }
  end

  def group_status_tag(group)
    tag.span(group_status_label(group.status), class: "tag #{STATUS_TAG_CLASSES.fetch(group.status)}")
  end

  def seats_left_tag(group)
    seats = group.remaining_seats
    css_class = seats.negative? ? "has-text-danger has-text-weight-bold" : "has-text-weight-semibold"
    tag.span(seats, class: css_class)
  end

  # Above this many seats the public booking page says nothing about
  # availability: the count is there to signal a date is running out, not to
  # expose how full every date is.
  LAST_SEATS_THRESHOLD = 6

  def last_seats_notice(group)
    seats = group.public_remaining_seats
    return if seats > LAST_SEATS_THRESHOLD

    tag.span(t("public.reservations.new.last_seats", count: seats), class: "booking-slot-seats")
  end

  def group_label(group)
    [
      (l(group.date, format: :day_short) if group.date),
      (l(group.time, format: :hour_minute) if group.time)
    ].compact.join(" ")
  end

  # Unique per-event name that lets the shared event image morph between the
  # public reservation list and the reservation form via CSS view transitions.
  def reservation_image_transition_name(event)
    "reservation-image-#{event.id}"
  end

  def group_full_datetime(group, titleize: false)
    return "" if group.date.blank? || group.time.blank?

    weekday = l(group.date, format: "%A")
    month = l(group.date, format: "%B")
    weekday = weekday.capitalize if titleize
    month = month.capitalize if titleize

    "#{weekday} #{l(group.date, format: '%d')} #{month} ore #{l(group.time, format: :hour_minute)}"
  end
end

module EventsHelper
  # Renders a money input: step 0.1 so amounts can be entered to the tenth (e.g.
  # 10.20) and the spinner moves in tenths, with the value formatted to two decimals
  # so stored prices read as "15.00" rather than "15.0".
  def price_input(form, attribute)
    value = form.object.public_send(attribute)
    form.input attribute,
               label_html: { class: "is-small" },
               input_html: { step: 0.1, min: 0, value: (format("%.2f", value) if value) }
  end
end

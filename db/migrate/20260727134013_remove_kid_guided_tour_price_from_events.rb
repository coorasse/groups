class RemoveKidGuidedTourPriceFromEvents < ActiveRecord::Migration[8.1]
  def change
    remove_column :events, :kid_guided_tour_price, :decimal,
      precision: 8, scale: 2, default: "0.0", null: false
  end
end

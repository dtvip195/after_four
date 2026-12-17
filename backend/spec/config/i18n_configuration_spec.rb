require "rails_helper"

RSpec.describe "I18n platform configuration" do
  it "restricts user-facing locale selection to Vietnamese" do
    expect(I18n.available_locales).to contain_exactly(:vi)
    expect(I18n.default_locale).to eq(:vi)
    expect(I18n.enforce_available_locales).to be(true)
  end

  it "loads Vietnamese Rails translations" do
    expect(I18n.t("errors.messages.accepted", locale: :vi)).to eq("phải được đồng ý")
  end

  it "does not silently fall back to English copy" do
    expect(I18n.t("after_four.deliberately_absent", locale: :vi))
      .to eq("Translation missing: vi.after_four.deliberately_absent")
  end

  it "rejects English and other locales outside the allowlist" do
    expect { I18n.with_locale(:en) { I18n.t("errors.messages.invalid") } }
      .to raise_error(I18n::InvalidLocale)
    expect { I18n.with_locale(:ja) { I18n.t("errors.messages.invalid") } }
      .to raise_error(I18n::InvalidLocale)
  end
end

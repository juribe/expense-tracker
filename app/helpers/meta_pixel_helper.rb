# MetaPixelHelper
# Builds the consent settings control only when the pixel is configured.
#
# Example: meta_pixel_cookie_settings_button
module MetaPixelHelper
  def meta_pixel_cookie_settings_button(label = "Configurar cookies", class_name: "tracking-consent-reset", &block)
    return unless meta_pixel_configured?

    content = block ? capture(&block) : label
    button_tag(content, type: "button", class: class_name, data: { tracking_consent_reset: true })
  end
end

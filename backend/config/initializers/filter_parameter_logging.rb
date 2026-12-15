# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += [
  :passw, :email, :phone, :authorization, :cookie, :csrf, :secret, :token,
  :_key, :crypt, :salt, :certificate, :otp, :pin, :ssn, :cvv, :cvc,
  :provider_payload, :provider_signature, :account_holder, :account_number, :qr_payload
]

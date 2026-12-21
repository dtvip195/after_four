module SessionCookieTestSupport
  def session_cookie_from(response, cookie_name: Rails.configuration.x.identity.session_cookie_name)
    header = Array(response.headers.fetch("Set-Cookie"))
      .find { |cookie| cookie.start_with?("#{cookie_name}=") }

    raise "Expected #{cookie_name} in Set-Cookie" unless header

    header.split(";", 2).first
  end
end

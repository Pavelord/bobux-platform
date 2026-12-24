extends RefCounted
## Only display local copy. HTTP bodies, server messages and user identifiers
## must never become part of the login label, including on malformed replies.

static func message(result: Dictionary, signup: bool, locale: String) -> String:
	var ru := locale.replace("-", "_").get_slice("_", 0).to_lower() == "ru"
	var status: int = result.get("status", 0) if result.get("status") is int else 0
	var payload: Variant = result.get("data")
	var code: String = payload.get("code", "") if payload is Dictionary and payload.get("code") is String else ""
	var password_grant: bool = result.get("endpoint") is String and result.get("endpoint") == "sign_in_with_credentials" and not signup
	if status == 426:
		return "Обновите Bobux с официального сайта. Не вводите пароль в старой версии." if ru else "Update Bobux from the official site. Do not enter your password in the old version."
	if status == 429:
		return "Слишком много попыток. Попробуйте через несколько минут." if ru else "Too many attempts. Try again in a few minutes."
	if signup and status == 503 and code == "signup_paused":
		return "Регистрация приостановлена. Если у вас уже есть аккаунт, нажмите «Войти»." if ru else "Registration is paused. Already have an account? Select Log In."
	if status >= 500:
		return "Сервис временно недоступен. Попробуйте позже." if ru else "The service is temporarily unavailable. Try again later."
	if status == 401:
		# The current service also uses request_rejected for an expired session.
		var denied: bool = code == "request_rejected" and payload.get("message") is String and payload.get("message") == "Проверьте имя и пароль"
		if password_grant and (denied or code in ["invalid_grant", "invalid_credentials"]):
			return "Проверьте имя игрока (не почту), пароль и раскладку клавиатуры." if ru else "Check your username (not email), password and keyboard layout."
		return "Не удалось подтвердить сессию. Войдите заново." if ru else "Could not verify your session. Sign in again."
	if status == 0:
		match result.get("error"):
			"Username must be at least 3 characters long.":
				return "Введите имя игрока длиной от 3 символов." if ru else "Enter a username of at least 3 characters."
			"Enter your password.":
				return "Введите пароль." if ru else "Enter your password."
		return "Не удалось связаться с Bobux. Проверьте подключение." if ru else "Could not reach Bobux. Check your connection."
	if signup:
		if status == 409:
			return "Не удалось создать аккаунт. Попробуйте другое имя." if ru else "Could not create an account. Try another username."
		return "Регистрация сейчас недоступна. Попробуйте позже." if ru else "Registration is unavailable. Try again later."
	return "Не удалось войти. Попробуйте позже." if ru else "Could not sign in. Try again later."

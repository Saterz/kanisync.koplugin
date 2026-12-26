const ALPHABET = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ";
const LENGTH = 8;

const input = document.getElementById("code");
const form = document.getElementById("pair-form");
const error = document.getElementById("error");
const button = document.getElementById("submit");

function sanitize(value) {
  return value
    .toUpperCase()
    .split("")
    .filter(function (ch) {
      return ALPHABET.indexOf(ch) !== -1;
    })
    .join("")
    .slice(0, LENGTH);
}

input.addEventListener("input", () => {
  const clean = sanitize(input.value);
  if (clean !== input.value) input.value = clean;
  input.setAttribute("aria-invalid", "false");
  error.textContent = "";
});

form.addEventListener("submit", async (event) => {
  event.preventDefault();

  const code = sanitize(input.value);
  input.value = code;

  if (code.length !== LENGTH) {
    input.setAttribute("aria-invalid", "true");
    error.textContent = "Please enter all " + LENGTH + " characters.";
    input.focus();
    return;
  }

  button.disabled = true;
  button.textContent = "Pairing…";

  let response;

  try {
    response = await fetch(
      window.location.origin +
        `/device?pairingCode=${encodeURIComponent(code)}`,
      {
        method: "POST",
      },
    );

    let body;
    try {
      body = await response.json();
    } catch {}

    if (!response.ok) {
      input.setAttribute("aria-invalid", "true");
      error.textContent = body?.error ?? "An unexpected error occurred";
      button.disabled = false;
      button.textContent = "Continue";
      return;
    }

    error.textContent = "";
    button.disabled = false;
    button.textContent = "Paired!";
    window.location.assign(body.authorization_url);
  } catch {
    error.textContent = "Network error. Please try again.";
    button.disabled = false;
    button.textContent = "Continue";
    return;
  }
});

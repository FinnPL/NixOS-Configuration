{...}: {
  programs.git = {
    enable = true;
    settings.user = {
      name = "FinnPL";
      email = "contact@lippok.eu";
    };
  };
}

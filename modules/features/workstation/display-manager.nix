{
  den.aspects.display-manager.nixos.services.greetd = {
    enable = true;
    settings.default_session.user = "greeter";
  };
}

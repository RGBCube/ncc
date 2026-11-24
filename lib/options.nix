{ self }:
{
  options.getChildOptions = { type, loc, ... }: type.getSubOptions loc;
}

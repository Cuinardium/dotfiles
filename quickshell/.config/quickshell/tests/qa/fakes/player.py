import os,dbus,dbus.service,dbus.mainloop.glib
from gi.repository import GLib
dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus=dbus.SessionBus(); P='org.freedesktop.DBus.Properties'; PL='org.mpris.MediaPlayer2.Player'
def log(s): open(os.environ['QA_DIR']+'/calls.log','a').write(s+'\n')
class Pl(dbus.service.Object):
    def __init__(s,b,n,path):
        s.n=n; s.bn=dbus.service.BusName('org.mpris.MediaPlayer2.'+n,b); super().__init__(b,path)
    def props(s,i):
        if i!=PL: return {'Identity':s.n,'CanQuit':False,'CanRaise':False,'HasTrackList':False,'DesktopEntry':'','SupportedUriSchemes':dbus.Array([],signature='s'),'SupportedMimeTypes':dbus.Array([],signature='s')}
        return {'PlaybackStatus':'Paused','Metadata':dbus.Dictionary({'mpris:trackid':dbus.ObjectPath('/t/1'),'mpris:length':dbus.Int64(200000000),'xesam:title':'Song '+s.n},signature='sv'),'Position':dbus.Int64(50000000),'CanPlay':True,'CanPause':True,'CanSeek':True,'CanControl':True,'CanGoNext':False,'CanGoPrevious':False,'Rate':1.0,'MinimumRate':1.0,'MaximumRate':1.0,'Volume':1.0}
    @dbus.service.method(P,in_signature='ss',out_signature='v')
    def Get(s,i,p): return s.props(i)[p]
    @dbus.service.method(P,in_signature='s',out_signature='a{sv}')
    def GetAll(s,i): return s.props(i)
    @dbus.service.method(PL)
    def PlayPause(s): log(s.n+' toggle')
    @dbus.service.method(PL)
    def Play(s): log(s.n+' toggle')
    @dbus.service.method(PL)
    def Pause(s): log(s.n+' toggle')
    @dbus.service.method(PL,in_signature='x')
    def Seek(s,o): log(f'{s.n} seek {int(o)//1000000}')
    @dbus.service.method(PL,in_signature='ox')
    def SetPosition(s,t,o): log(f'{s.n} setpos {int(o)//1000000}')
import sys
Pl(bus,sys.argv[1],'/org/mpris/MediaPlayer2'); GLib.MainLoop().run()

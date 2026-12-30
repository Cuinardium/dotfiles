# Fake tray app: logs what it is asked, offers a menu with a submenu.
import os,dbus,dbus.service,dbus.mainloop.glib
from gi.repository import GLib
dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus=dbus.SessionBus(); name=dbus.service.BusName('org.kde.StatusNotifierItem-9-1',bus)
def log(s): open(os.environ['QA_DIR']+'/calls.log','a').write(s+'\n')
I='org.kde.StatusNotifierItem'; M='com.canonical.dbusmenu'; P='org.freedesktop.DBus.Properties'
class Item(dbus.service.Object):
    pr={'Id':'faketray','Title':'Fake Tray','Status':'Active','Category':'ApplicationStatus','IconName':'firefox','ItemIsMenu':False,'Menu':dbus.ObjectPath('/Menu')}
    @dbus.service.method(P,in_signature='ss',out_signature='v')
    def Get(s,i,p): return s.pr[p]
    @dbus.service.method(P,in_signature='s',out_signature='a{sv}')
    def GetAll(s,i): return s.pr
    @dbus.service.method(I,in_signature='ii')
    def Activate(s,x,y): log('tray activate')
    @dbus.service.method(I,in_signature='ii')
    def SecondaryActivate(s,x,y): log('tray secondary')
    @dbus.service.method(I,in_signature='is')
    def Scroll(s,d,o): log(f'tray scroll {d} {o}')
T={1:({'label':'Open _Thing'},[]),2:({'label':'More','children-display':'submenu'},[3]),3:({'label':'Deep'},[])}
def node(i,d=9):
    p,c=T.get(i,({'children-display':'submenu'},[1,2]))
    return dbus.Struct((dbus.Int32(i),dbus.Dictionary(p,signature='sv'),dbus.Array([node(k,d-1) for k in c] if d else [],signature='v')),signature='ia{sv}av',variant_level=1 if i else 0)
class Menu(dbus.service.Object):
    @dbus.service.method(P,in_signature='ss',out_signature='v')
    def Get(s,i,p): return {'Version':dbus.UInt32(3),'Status':'normal','TextDirection':'ltr'}.get(p,'')
    @dbus.service.method(P,in_signature='s',out_signature='a{sv}')
    def GetAll(s,i): return {'Version':dbus.UInt32(3),'Status':'normal','TextDirection':'ltr'}
    @dbus.service.method(M,in_signature='iias',out_signature='u(ia{sv}av)')
    def GetLayout(s,p,d,n): return dbus.UInt32(1),node(int(p))
    @dbus.service.method(M,in_signature='i',out_signature='b')
    def AboutToShow(s,i): return False
    @dbus.service.method(M,in_signature='isvu')
    def Event(s,i,e,d,t):
        if e=='clicked': log(f'tray menu {int(i)}')
Item(bus,'/StatusNotifierItem'); Menu(bus,'/Menu')


def register(owner):
    # Again whenever the shell restarts, as real ones do.
    if owner:
        watcher = bus.get_object('org.kde.StatusNotifierWatcher', '/StatusNotifierWatcher')
        dbus.Interface(watcher, 'org.kde.StatusNotifierWatcher').RegisterStatusNotifierItem('org.kde.StatusNotifierItem-9-1')


bus.watch_name_owner('org.kde.StatusNotifierWatcher', register)
GLib.MainLoop().run()

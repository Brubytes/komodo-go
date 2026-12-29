# Home Screen widgets. Glance creates the tap actions by name and remembers
# placed widgets by class name, so R8 must not rename, merge or trim them.
-keep class com.brubytes.komodo_go.widgets.** { *; }

# Dobrowolne wsparcie ZmojejBiblioteki

ZmojejBiblioteki pozostaje bezpłatna. Katalogowanie i wypożyczenia, biblioteki
dowolnej wielkości oraz kopie zapasowe i przywracanie są dostępne bez wpłat.
Aplikacja nie oferuje abonamentów, reklam ani płatnych funkcji biblioteki.
Wpłata przez BuyCoffee.to nie daje żadnej nagrody. Kosmetyczna odznaka na
Androidzie ma osobną ścieżkę zakupu w Google Play.

## Gdzie znajduje się wsparcie

- **Safari na iPhonie:** w aplikacji otwórz **Pomoc → Wesprzyj ZmojejBiblioteki**. Ekran jest
  dostępny offline po przygotowaniu zasobów aplikacji. Przycisk **☕ Wesprzyj
  projekt** otwiera zewnętrzną kartę po dotknięciu. Witryna płatności wymaga sieci.
- **Strona wejściowa w tym repozytorium:** sekcja wsparcia jest pod przyciskami
  otwarcia aplikacji i instalacji. Link ma atrybuty `target="_blank"` i
  `rel="noopener noreferrer"`.
- **Domena `mojabiblioteka.app`:** wcześniejsza dokumentacja wskazuje ją jako
  adres osobnej strony marketingowej. Stan domeny wymaga potwierdzenia. Jej źródło nie jest częścią tego repozytorium.
  Fragment do wstawienia przed końcem istniejącej stopki znajduje się poniżej.
  Przed publikacją należy potwierdzić źródło i hosting oraz ścieżkę Safari do
  aplikacji HTTPS. Zachowaj główne odnośniki Google Play dla Androida i kieruj
  Safari na iPhonie do wersji przeglądarkowej. Komputery pozostają środowiskiem testowym.
- **Android:** **Pomoc → Wesprzyj ZmojejBiblioteki** zawiera integrację Google Play dla
  jednorazowego zakupu **Przyjaciel Biblioteki**. Ekran pokazuje grafikę
  dostarczoną przez właściciela aplikacji. Po potwierdzeniu zakupu ta sama
  odznaka pojawia się po lewej stronie tytułu **Pomoc**. Zakup jest dostępny
  wyłącznie w kompilacji debug z flagą `PLAY_SUPPORTER_LICENSE_TEST=true`
  po włączeniu przełącznika **Testowanie zakupów Google Play**.
  Flaga `PLAY_SUPPORTER_BILLING_TEST=true` udostępnia **Symuluj zakup odznaki**.
  Ekran Androida nie otwiera BuyCoffee.to. Konfigurację produktu,
  testowanie i warunki uruchomienia opisuje [osobna lista kontrolna](google_play_supporter_badge.md).

## Konfiguracja i prywatność

Platformą dobrowolnych wpłat dla Safari jest BuyCoffee.to. [Konfiguracja](../assets/support.json)
zawiera adres [buycoffee.to/moja-biblioteka](https://buycoffee.to/moja-biblioteka).
Flutter Web i strona wejściowa używają tego samego pliku. Dozwolony jest wyłącznie
adres HTTPS w domenie buycoffee.to z prostą nazwą profilu, bez parametrów, fragmentu,
portu czy danych logowania. Błędna konfiguracja ukrywa akcję. Po zmianie konfiguracji
zbuduj ponownie cały artefakt webowy i odśwież spis zasobów offline.

Otwarcie linku nie przekazuje danych biblioteki ani adresu strony odsyłającej.
BuyCoffee.to obsługuje płatność w swojej witrynie. Aplikacja nie otrzymuje danych
płatności, nie zapisuje historii wpłat, nie identyfikuje wspierających i nie śledzi
otwarć linku. Aplikacja działa bez konta i bez połączenia z BuyCoffee.to.

## Warunki publikacji

Adres profilu zwrócił HTTP 200 i tytuł „Postaw kawę dla moja Biblioteka”.
Właściciel projektu musi przed publiczną publikacją potwierdzić kontrolę nad
profilem, gotowość do przyjmowania wpłat i brak opcji cyklicznych lub nagród
skonfigurowanych dla projektu. Nie wykonano płatności.

[Google Play](https://support.google.com/googleplay/android-developer/answer/10281818?hl=en)
uzależnia wyjątek dla płatności między osobami od przekazania 100% wpłaty twórcy
oraz braku treści, usług lub nagród cyfrowych w zamian.
[BuyCoffee.to](https://buycoffee.to/rules/pl/serwis.pdf) podaje 10% prowizji od
jednorazowych wpłat (7,5% opłaty serwisowej i 2,5% kosztu transakcji). Sama
rezygnacja z korzyści nie spełnia warunku 100%. Zewnętrzna ścieżka płatności
BuyCoffee pozostaje przeznaczona dla Safari i strony wejściowej. Publikacja
strony i aplikacji webowej ma osobne warunki weryfikacji.

## Odznaka Google Play

Google Play podaje cenę, obsługuje płatność i przechowuje własność zakupu.
Na tym samym koncie odznakę można odzyskać także po reinstalacji lub zmianie
urządzenia. Przycisk **Przywróć zakup** ponownie sprawdza konto Play. Odznaka
nie trafia do kopii biblioteki. Aplikacja nie przesyła zawartości biblioteki,
nie zapisuje tokenów zakupu na dysku i nie łączy zakupów z wpłatami BuyCoffee.

W kompilacji testowej aplikacja sprawdza własność w kliencie Google Play.
Jednoznaczna odpowiedź o braku zakupu usuwa odznakę. Błąd połączenia zachowuje
poprzedni stan w bieżącej sesji. Zwrot lub zmiana konta są widoczne po
odświeżeniu danych Play. Szczegóły ograniczeń i blokady produkcyjnej opisuje
[lista kontrolna Google Play](google_play_supporter_badge.md).

## Testowanie

Uruchom `flutter test test/support_test.dart` i pełne kontrole CI. Po zbudowaniu
webu wykonaj [weryfikację Safari i trybu offline](task33_iphone_safari.md).
Zapisz testową książkę, otwórz ekran informacji i wróć. Sprawdź, czy rekord
przetrwał przeładowanie także przy braku sieci. Po przywróceniu połączenia
dotknij przycisku, sprawdź adres nowej karty i wróć do biblioteki. Na Androidzie
uruchom też `flutter test test/supporter_billing_test.dart` i sprawdź działanie
samouczka, kopii zapasowych, skanera i wypożyczeń.

## Fragment stopki dla oficjalnej strony

Wstaw w miejscu przeznaczonym na informacje dodatkowe. W miejsce `SUPPORT_URL`
wstaw aktualną wartość z pliku konfiguracyjnego po weryfikacji profilu.

```html
<section aria-labelledby="support-title">
  <h2 id="support-title">☕ Wesprzyj rozwój ZmojejBiblioteki</h2>
  <p>ZmojejBiblioteki to darmowa aplikacja do katalogowania książek i zarządzania wypożyczeniami.</p>
  <p>Jeśli aplikacja jest dla Ciebie przydatna, możesz dobrowolnie wesprzeć jej dalszy rozwój.</p>
  <p>Wsparcie jest całkowicie opcjonalne i nie wiąże się z żadnymi dodatkowymi korzyściami. Wszystkie funkcje aplikacji pozostają bezpłatne.</p>
  <p>❤️ Dziękuję za każde wsparcie!</p>
  <a href="SUPPORT_URL" target="_blank" rel="noopener noreferrer">☕ Wesprzyj projekt</a>
</section>
```

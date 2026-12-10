workspace "СРНО" "Модель C4 системи автоматичного розпізнавання небезпечних об'єктів у відеопотоках (ЛР № 8)" {

    !impliedRelationships false

    model {

        // Особи - актори ЛР № 6 і отримувач повідомлень
        operator = person "Оператор служби безпеки" "Перевіряє сповіщення за відеодоказом, фіксує рішення, ескалює інциденти"
        admin = person "Адміністратор системи" "Реєструє камери, задає зони детекції, пороги чутливості й ролі"
        head = person "Керівник служби безпеки" "Переглядає журнал інцидентів і формує звіти"
        responseTeam = person "Група реагування" "Отримує повідомлення про підтверджений інцидент поза Системою"

        // Зовнішні системи - другорядні актори ЛР № 6 (ES-01...ES-03)
        vms = softwareSystem "Система відеоспостереження закладу" "IP-камери, що надають відеопотоки" "External"
        notify = softwareSystem "Сервіс сповіщень" "Доставляє SMS, Email і push-повідомлення" "External"
        sso = softwareSystem "Служба автентифікації закладу" "Перевіряє облікові дані працівників" "External"

        srno = softwareSystem "СРНО" "Автоматичне виявлення зброї та залишених предметів у відеопотоках, сповіщення оператора, ескалація й облік інцидентів" {

            web = container "Веб-панель" "Панель оператора, налаштування адміністратора, журнал і звіти" "TypeScript, React (SPA)" "Browser"

            api = container "СРНО API" "Логіка прецедентів UC-01...UC-05, UC-07...UC-11, авторизація запитів, доставка сповіщень на панель" "Python, FastAPI" {

                group "Шар представлення" {
                    authFilter = component "Фільтр автентифікації" "Перевіряє токен OIDC і право ролі (UC-01, QR-03)" "FastAPI dependency, PyJWT"
                    alertCtl = component "Контролер сповіщень" "Запити верифікації, перегляду доказу й ескалації (UC-07...UC-09)" "FastAPI router"
                    configCtl = component "Контролер конфігурації" "Камери, зони, пороги, ролі (UC-02...UC-05)" "FastAPI router"
                    reportCtl = component "Контролер журналу й звітів" "Журнал інцидентів і звіти за період (UC-10, UC-11)" "FastAPI router"
                    wsGateway = component "WebSocket-шлюз панелі" "Надсилає на панель нові сповіщення й статуси (FR-07)" "FastAPI WebSocket"
                }

                group "Шар застосунку й домену" {
                    verifyMgr = component "Керування верифікацією" "Сценарії UC-07, UC-08; доменні класи Сповіщення, Верифікація" "Python-модуль"
                    escalationMgr = component "Керування ескалацією" "Сценарій UC-09: повтори доставки в межах 10 с; клас Ескалація" "Python-модуль"
                    configSvc = component "Сервіс конфігурації" "Зміни камер, зон, порогів і ролей із записом аудиту (QR-04)" "Python-модуль"
                    reportSvc = component "Сервіс журналу й звітів" "Вибірка інцидентів і агрегування за період" "Python-модуль"
                }

                group "Шар інфраструктури" {
                    repos = component "Репозиторії MySQL" "Реалізують ІРепозиторійСповіщень, ІРепозиторійГрупРеагування та репозиторії конфігурації (патерн Repository)" "SQLAlchemy"
                    evidenceAdapter = component "Адаптер сховища доказів" "Реалізує ІСховищеДоказів: читає, розшифровує фрагмент і перевіряє sha256 (патерн Adapter)" "Python, boto3, cryptography"
                    notifyAdapter = component "Адаптер сервісу сповіщень" "Реалізує ІСповіщенняГрупи: виклик API сервісу сповіщень (патерн Adapter)" "Python, httpx"
                    eventAdapter = component "Адаптер подій" "Отримує події нових сповіщень, публікує зміни конфігурації" "Python, redis-py"
                }
            }

            analyzer = container "Сервіс аналізу відео" "Приймає відеопотоки, обмежує кадри зонами, розпізнає об'єкти, формує сповіщення й відеодоказ (UC-06)" "Python, OpenCV, PyTorch (YOLO), CUDA"

            db = container "База даних srno" "12 таблиць ЛР № 4: role, app_user, camera, detection_zone, object_category, zone_threshold, alert, video_evidence, verification, response_group, escalation, audit_record" "MySQL 8.0" "Database"

            evidence = container "Сховище відеодоказів" "Зашифровані відеофрагменти й кадри з виділеним об'єктом" "MinIO (S3-сумісне), AES-256-GCM" "Database"

            broker = container "Брокер подій" "Потоки подій «сповіщення створено» та «конфігурацію змінено»" "Redis Streams" "Queue"
        }

        // Рівень 1 - системний контекст (без технологій)
        operator -> srno "Отримує сповіщення, перевіряє їх і ескалює інциденти"
        admin -> srno "Налаштовує камери, зони, пороги й ролі"
        head -> srno "Переглядає журнал інцидентів і звіти"
        srno -> vms "Отримує відеопотоки камер"
        srno -> sso "Перевіряє облікові дані користувачів"
        srno -> notify "Надсилає повідомлення про підтверджені інциденти"
        notify -> responseTeam "Доставляє повідомлення про інцидент"

        // Рівень 2 - контейнери
        operator -> web "Перевіряє й ескалює сповіщення" "HTTPS"
        admin -> web "Налаштовує систему" "HTTPS"
        head -> web "Переглядає журнал і звіти" "HTTPS"
        web -> sso "Перенаправляє користувача на вхід" "OIDC/HTTPS"
        web -> api "Викликає API з токеном, отримує сповіщення" "JSON/HTTPS, WebSocket"
        api -> sso "Отримує ключі перевірки токенів" "OIDC/HTTPS (JWKS)"
        api -> db "Читає й записує дані" "SQL/TCP"
        api -> evidence "Читає відеодокази" "S3 API/HTTPS"
        api -> broker "Отримує події сповіщень, публікує зміни конфігурації" "Redis Streams" "Async"
        api -> notify "Надсилає повідомлення групі реагування" "JSON/HTTPS"
        analyzer -> vms "Отримує відеопотоки" "RTSP/ONVIF"
        analyzer -> db "Читає конфігурацію зон і порогів, записує сповіщення" "SQL/TCP"
        analyzer -> evidence "Записує зашифровані відеофрагменти" "S3 API/HTTPS"
        analyzer -> broker "Публікує події сповіщень, отримує зміни конфігурації" "Redis Streams" "Async"

        // Рівень 3 - компоненти СРНО API
        web -> authFilter "Надсилає запити з токеном доступу" "JSON/HTTPS"
        web -> wsGateway "Тримає з'єднання панелі" "WebSocket/TLS"
        authFilter -> sso "Отримує відкриті ключі" "OIDC/HTTPS (JWKS)"
        authFilter -> alertCtl "Передає запит оператора"
        authFilter -> configCtl "Передає запит адміністратора"
        authFilter -> reportCtl "Передає запит керівника"
        alertCtl -> verifyMgr "Викликає UC-07, UC-08"
        alertCtl -> escalationMgr "Викликає UC-09"
        configCtl -> configSvc "Викликає UC-02...UC-05"
        reportCtl -> reportSvc "Викликає UC-10, UC-11"
        verifyMgr -> repos "Читає й зберігає агрегат «Сповіщення»"
        verifyMgr -> evidenceAdapter "Отримує відеофрагмент"
        escalationMgr -> repos "Читає сповіщення й групу, зберігає ескалацію"
        escalationMgr -> notifyAdapter "Надсилає повідомлення групі"
        configSvc -> repos "Зберігає конфігурацію й записи аудиту"
        configSvc -> eventAdapter "Повідомляє про зміну конфігурації" "" "Async"
        reportSvc -> repos "Читає журнал за період"
        eventAdapter -> wsGateway "Передає нове сповіщення на панель" "" "Async"
        repos -> db "Читає й записує дані" "SQL/TCP"
        evidenceAdapter -> evidence "Читає зашифрований фрагмент" "S3 API/HTTPS"
        notifyAdapter -> notify "Надсилає повідомлення" "JSON/HTTPS"
        eventAdapter -> broker "Отримує й публікує події" "Redis Streams" "Async"

        // Розгортання
        prod = deploymentEnvironment "Production" {

            deploymentNode "Робоча станція центру моніторингу" "" "Windows 11, веб-браузер Chromium" {
                webInst = containerInstance web
            }

            deploymentNode "Мережа відеоспостереження" "" "IP-камери, окрема VLAN" {
                vmsInst = softwareSystemInstance vms
            }

            deploymentNode "Серверна закладу" "" "Локальна мережа закладу" {

                deploymentNode "Сервер застосунків" "" "Ubuntu Server 24.04 LTS, Docker Engine" {
                    proxy = infrastructureNode "Зворотний проксі" "TLS, роздача SPA, маршрутизація /api і /ws" "nginx"
                    apiInst = containerInstance api
                    brokerInst = containerInstance broker
                }

                deploymentNode "GPU-сервер аналізу" "" "Ubuntu Server 24.04 LTS, NVIDIA GPU, Docker + NVIDIA Container Toolkit" "" "2" {
                    analyzerInst = containerInstance analyzer
                }

                deploymentNode "Сервер бази даних" "" "Ubuntu Server 24.04 LTS" {
                    deploymentNode "СКБД" "" "MySQL 8.0 Community Server" {
                        dbInst = containerInstance db
                    }
                }

                deploymentNode "Сховище даних" "" "NAS, RAID 6, MinIO Server" {
                    evidenceInst = containerInstance evidence
                }
            }

            webInst -> proxy "Завантажує SPA, надсилає запити й WebSocket" "HTTPS/WSS, порт 443"
            proxy -> apiInst "Передає запити до API" "HTTP, порт 8000"
        }
    }

    views {

        systemContext srno "Context" "Діаграма системного контексту СРНО" {
            include *
            autoLayout lr
        }

        container srno "Containers" "Діаграма контейнерів СРНО" {
            include *
            // зв'язок показано на діаграмі контексту
            exclude relationship==notify->responseTeam
            autoLayout tb
        }

        component api "Components" "Діаграма компонентів контейнера СРНО API" {
            include *
            // зв'язок показано на діаграмі контейнерів
            exclude relationship==web->sso
            autoLayout tb
        }

        dynamic srno "UC09" "Динамічна діаграма UC-09 «Ескалювати інцидент групі реагування»" {
            operator -> web "Натискає «Ескалювати» для підтвердженого сповіщення"
            web -> api "Надсилає запит на ескалацію з токеном"
            api -> db "Читає сповіщення з верифікацією та активну групу реагування"
            api -> db "Зберігає ескалацію зі статусом pending"
            api -> notify "Надсилає повідомлення групі (повтори до 10 с)"
            notify -> responseTeam "Доставляє повідомлення про інцидент"
            api -> db "Фіксує статус доставки delivered і час надсилання"
            autoLayout lr
        }

        deployment srno prod "Deployment" "Діаграма розгортання, середовище Production" {
            include *
            // запити від браузера проходять через зворотний проксі
            exclude relationship==webInst->apiInst
            autoLayout lr
        }

        styles {
            element "Element" {
                color #ffffff
            }
            element "Person" {
                shape Person
                background #08427b
            }
            element "Software System" {
                background #1168bd
            }
            element "External" {
                background #8b8b8b
            }
            element "Container" {
                background #438dd5
            }
            element "Browser" {
                shape WebBrowser
            }
            element "Database" {
                shape Cylinder
            }
            element "Queue" {
                shape Pipe
            }
            element "Component" {
                background #85bbf0
                color #000000
            }
            element "Infrastructure Node" {
                background #e5e5e5
                color #000000
            }
            relationship "Relationship" {
                style dashed
            }
            relationship "Async" {
                style dotted
            }
        }
    }
}
